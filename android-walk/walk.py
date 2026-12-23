"""A first-time reader on a clean Android phone: opens the app, picks a medicine and a dose, opens a price and lands on that seller's page.
It never presses the link that leads on to the seller: that is a partner's tracked link, and a robot is no reader."""
import json, re, subprocess, sys, time, xml.etree.ElementTree as ET

OUT, APP = sys.argv[1], "co.glp1prices.app"
FEED = json.load(open(f"{OUT}/feed.json"))
problems = []


def adb(*args, binary=False, wait=90):
    out = subprocess.run(["adb", *args], capture_output=True, timeout=wait).stdout
    return out if binary else out.decode(errors="replace")


def nodes():
    for _ in range(6):
        adb("shell", "uiautomator", "dump", "/sdcard/ui.xml")
        try:
            root = ET.fromstring(adb("exec-out", "cat", "/sdcard/ui.xml"))
        except ET.ParseError:
            time.sleep(1)
            continue
        found = []
        for n in root.iter("node"):
            box = [int(v) for v in re.findall(r"-?\d+", n.get("bounds", ""))]
            for words in {n.get("text"), n.get("content-desc")} - {"", None}:
                if box[3] > box[1] and box[2] > box[0]:
                    found.append((words, box))
        return found
    return []


def look(words, seconds=15, last=False):
    until = time.time() + seconds
    while True:
        hits = [b for w, b in nodes() if (words.search(w) if isinstance(words, re.Pattern) else w == words)]
        if hits:
            return hits[-1 if last else 0]
        if time.time() > until:
            return None
        time.sleep(0.6)


def tap(words, **how):
    box = look(words, **how)
    if not box:
        shot("missing")
        sys.exit(f"not on the screen: {words}\n" + "\n".join(w for w, _ in nodes()))
    adb("shell", "input", "tap", str((box[0] + box[2]) // 2), str((box[1] + box[3]) // 2))
    time.sleep(1.3)


def swipe(x1, y1, x2, y2):
    # Measured on a 1080 x 2400 screen, so in that screen's shares on any other.
    x1, x2, y1, y2 = (round(v) for v in (x1 * WIDE / 1080, x2 * WIDE / 1080, y1 * TALL / 2400, y2 * TALL / 2400))
    adb("shell", "input", "swipe", *map(str, (x1, y1, x2, y2)), "450")
    time.sleep(1.1)


def chip(words, beside):
    """Taps a chip of a row that scrolls sideways, found beside one that shows."""
    y = None
    for turn in range(10):
        if look(words, 1.5):
            return tap(words)
        row = look(beside, 5)
        y = (row[1] + row[3]) // 2 if row else y
        at = round(y * 2400 / TALL)
        swipe(*((900, at, 250, at) if turn < 5 else (250, at, 900, at)))
    tap(words)


def shot(name):
    open(f"{OUT}/{name}.png", "wb").write(adb("exec-out", "screencap", "-p", binary=True))


WIDE, TALL = map(int, re.findall(r"(\d+)x(\d+)", adb("shell", "wm", "size"))[-1])
PRICE = re.compile(r"^(From )?\$[\d,.]+.*(a month|days|weeks|pens|tablets)")
adb("root"); time.sleep(4)
# Chrome's own welcome screens are the phone's, not the app's: a reader has long passed them.
adb("shell", "echo 'chrome --disable-fre --no-default-browser-check --no-first-run' > /data/local/tmp/chrome-command-line")
adb("shell", "am", "set-debug-app", "--persistent", "com.android.chrome")
print(adb("install", "-r", "app.apk").strip()[-20:], "| version", re.findall(r"versionName=\S+|versionCode=\d+", adb("shell", "dumpsys", "package", APP))[:2])

t = time.time()
adb("shell", "am", "start", "-W", "-n", f"{APP}/.MainActivity")
look("GLP-1 prices", 40)
print(f"first open: prices on screen after {time.time() - t:.1f} s, with no question asked first")
shot("1-first-open")
time.sleep(12)
kept = adb("shell", f"find /data/data/{APP} -type f -size +60k | xargs ls -la")
print("files the app keeps:", kept.strip())


def dose_case(name, medicine, beside, dose):
    words = f"{dose['dose']} pill" if dose["form"] == "tablet" else dose["dose"]
    tap("By dose")
    look(re.compile("lowest first$"))
    chip(medicine["name"], beside)
    steps = [d for d in FEED["doses"] if d["medicine"] == medicine["id"]]
    first = f"{steps[0]['dose']} pill" if steps[0]["form"] == "tablet" else steps[0]["dose"]
    if look(f"{medicine['name']} {words}, lowest first", 3) is None:
        seen = [w for w, _ in nodes()]
        shown = next((w for w in (f"{s['dose']} pill" if s["form"] == "tablet" else s["dose"] for s in steps) if w in seen), first)
        chip(words, shown)
    title_words = f"{medicine['name']} {words}, lowest first"
    title = look(title_words, 8)
    if not title:
        problems.append(f"{name}: no list for {medicine['name']} {words}")
        return shot(f"{name}-list")
    shot(f"{name}-list")
    offers = {o["id"]: o for o in FEED["offers"]}
    wanted = {offers[p["offer"]]["sellerName"] for p in dose["prices"]}
    on_screen = [(w, b) for w, b in nodes() if w in wanted and b[1] > title[3]]
    seller = on_screen[0][0]
    tap(seller, last=False)
    if not look("See this price", 8):
        problems.append(f"{name}: {seller} did not open")
        return
    offer_words = [w for w, _ in nodes()]
    price = next((w for w in offer_words if PRICE.search(w)), None)
    shot(f"{name}-offer")
    land(name, medicine["name"], seller, price)
    # Back in the app, on the same price, then the list: read it to its end.
    adb("shell", "input", "keyevent", "BACK"); time.sleep(1.2)
    seen, still = set(), 0
    look(re.compile("lowest first$"), 8)
    for _ in range(40):
        now = {w for w, _ in nodes()} & wanted
        still = still + 1 if now <= seen else 0
        seen |= now
        if still >= 2:
            break
        swipe(540, 1750, 540, 800)
    print(f"{name}: {medicine['name']} {words} lists {len(seen)} of the {len(wanted)} sellers in today's prices", sorted(wanted - seen))
    if wanted - seen:
        problems.append(f"{name}: not listed {sorted(wanted - seen)}")
    # Back to the top, however long the list is: the medicines sit above its title, and a seller's row names one too.
    for _ in range(40):
        here = nodes()
        top = next((b[1] for w, b in here if w == title_words), None)
        if top and any(beside.search(w) and b[3] <= top for w, b in here):
            break
        swipe(540, 700, 540, 1900)


def land(name, medicine, seller, price):
    adb("logcat", "-c")
    tap("See this price")
    said, t = [], time.time()
    while time.time() - t < 45:
        said = [w for w, _ in nodes()]
        if "No thanks" in said:  # Chrome's own question on a new phone, asked once
            tap("No thanks")
            continue
        if any(f"{medicine} at {seller}" in w for w in said):
            break
        time.sleep(1)
    took = time.time() - t
    time.sleep(2)
    shot(f"{name}-page")
    said = [w for w, _ in nodes()]
    for _ in range(3):
        if any(re.search(r"^Get this price|You order this one from|opens in a new tab", w) for w in said):
            break
        swipe(540, 1700, 540, 900)
        said += [w for w, _ in nodes()]
        shot(f"{name}-page-2")
    right = any(f"{medicine} at {seller}" in w for w in said)
    way = [w for w in said if re.search(r"^Get this price|You order this one from|opens in a new tab", w)]
    print(f"{name}: {seller}, {price} | page names it: {right} after {took:.0f} s | way on: {way[:2]}")
    if not (right and way):
        problems.append(f"{name}: page for {seller} read {said[:25]}")
    adb("shell", "am", "force-stop", "com.android.chrome")
    adb("shell", "am", "start", "-W", "-n", f"{APP}/.MainActivity")
    look("See this price", 10)


medicines = {m["name"]: m for m in FEED["medicines"]}
for i, (name, dose, form) in enumerate([("Zepbound", "5 mg", "injection"), ("Wegovy", "4 mg", "tablet"), ("Foundayo", "0.8 mg", "tablet"), ("Wegovy", "0.25 mg", "injection")], 1):
    m = medicines.get(name)
    d = next((d for d in FEED["doses"] if m and d["medicine"] == m["id"] and d["dose"] == dose and d["form"] == form), None)
    if not d:
        problems.append(f"no {name} {dose} in today's prices")
        continue
    others = re.compile("^(" + "|".join(map(re.escape, medicines)) + ")$")
    dose_case(f"{i + 1}-{name.lower()}", m, others, d)

# A seller that pays us, from the list a first-time reader sees.
tap("Compare")
chip("Zepbound", re.compile("^(" + "|".join(map(re.escape, medicines)) + ")$"))
look(re.compile("^Tirzepatide from"), 8)
names = {o["sellerName"] for o in FEED["offers"] if o["medicine"] == medicines["Zepbound"]["id"]}
seller = next(w for w, _ in nodes() if w in names)
tap(seller)
look("See this price", 8)
shot("6-best-offer")
land("6-best", "Zepbound", seller, next((w for w, _ in nodes() if PRICE.search(w)), None))

crashes = [l for l in adb("logcat", "-d", "-b", "crash").splitlines() if APP in l]
if crashes:
    problems.append("crash: " + " ".join(crashes[:5]))
print("PROBLEMS:", *(problems or ["none"]), sep="\n  ")
print("WALK DONE")
