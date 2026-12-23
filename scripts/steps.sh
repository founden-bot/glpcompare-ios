#!/bin/bash
# What the next build does: the words in scripts/what (or scripts/what-<results branch>, for one Mac of two). walk: the robot goes through the app and keeps its pictures. looks: the same screens at night and with large letters. others: the first open and every screen on the smallest iPhone and on an iPad. shots: the App Store's
# pictures. film: a recording of a first open that ends at a seller. remind: a reminder that comes with the app closed and is tapped. ship: the build for the App Store.
OUT=/tmp/out; DD=/tmp/dd; WHAT=" $(cat "scripts/what-$RESULTS" 2>/dev/null || cat scripts/what) "
want() { [[ "$WHAT" == *" $1 "* ]]; }
errors() { grep -E "error:|warning: (variable|immutable|initialization|unused)" "$1" | sed "s#$PWD/##" | sort -u | head -80; }
xcodegen generate --quiet || exit 1
UDID=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
d=json.load(sys.stdin)["devices"]
c=[(rt,x) for rt,xs in d.items() if "iOS" in rt for x in xs if x["name"].startswith("iPhone") and "Pro Max" in x["name"]]
c.sort(key=lambda p:(p[0],p[1]["name"])); print(c[-1][1]["udid"])')
DEST="platform=iOS Simulator,id=$UDID"
if want walk || want looks || want others || want shots || want film || want remind; then
  (xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b) > /dev/null 2>&1 &
  xcodebuild build-for-testing -project GLPcompare.xcodeproj -scheme GLPcompare -destination "$DEST" -derivedDataPath $DD CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- > /tmp/build.log 2>&1 \
    || { errors /tmp/build.log > $OUT/errors.txt; tail -60 /tmp/build.log > $OUT/build-tail.log; echo "build failed"; exit 1; }
  wait
  errors /tmp/build.log > $OUT/warnings.txt
  xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
  # Safari's own first start takes a minute on a slow Mac: it has it behind it before the robot comes there.
  xcrun simctl openurl "$UDID" https://glpcompare.co/iphone-app > /dev/null 2>&1
  echo "built after $SECONDS s"; bash /tmp/send.sh part
fi
run() { # name tests...
  n=$1; shift; a=""; for t in "$@"; do a="$a -only-testing:GLPcompareUITests/$t"; done
  for try in 1 2 3; do
  rm -rf /tmp/$n.xcresult; eval "$BEFORE"
  xcodebuild test-without-building -project GLPcompare.xcodeproj -scheme GLPcompare -destination "$DEST" -derivedDataPath $DD $a \
    -parallel-testing-enabled NO -test-timeouts-enabled YES -default-test-execution-time-allowance ${LIMIT:-300} -maximum-test-execution-time-allowance ${LIMIT:-300} -resultBundlePath /tmp/$n.xcresult > /tmp/$n.log 2>&1
  code=$?
  # A slow Mac kills the robot before it has started, which says nothing about the app: it starts again.
  grep -qE "never finished bootstrapping|Timed out waiting for AX loaded|Failed to initialize for UI testing|failed to initialize for UI testing|Failed to get launch progress" /tmp/$n.log || break
  echo "$n: the robot did not start, again"
  done
  echo "$n exit $code after $SECONDS s"
  [ $code = 0 ] || tail -c 9000 /tmp/$n.log > "$OUT/$n-tail.log"
  grep -E "error:|Test Case.*(passed|failed)|Fatal|crash" /tmp/$n.log | sed "s#$PWD/##" | sort -u | head -60
  mkdir -p /tmp/$n.att "$OUT/$n"; rm -rf /tmp/$n.att; xcrun xcresulttool export attachments --path /tmp/$n.xcresult --output-path /tmp/$n.att > /dev/null 2>&1
  python3 - "/tmp/$n.att" "$OUT/$n" <<'P'
import json,os,shutil,sys
a,o=sys.argv[1:]
for t in json.load(open(a+"/manifest.json")):
    for x in t["attachments"]:
        n=x.get("suggestedHumanReadableName") or x["exportedFileName"]
        if n.endswith((".png",".jpg",".jpeg",".txt")): shutil.copy(a+"/"+x["exportedFileName"], o+"/"+n.split("_")[0]+os.path.splitext(n)[1])
P
  bash /tmp/send.sh part
}
if want walk; then
  run first WalkTests/testFirstOpenToSeller
  run rest WalkTests/testCompareSpendAndSettings WalkTests/testSellerWithoutALink
fi
if want looks; then
  xcrun simctl ui "$UDID" appearance dark; run dark LookTests/testDark; xcrun simctl ui "$UDID" appearance light
  xcrun simctl ui "$UDID" content_size accessibility-medium; run large LookTests/testLarge; xcrun simctl ui "$UDID" content_size large
fi
if want others; then
  # The smallest iPhone the app runs on, and an iPad: Apple's reviewers open iPhone apps on one.
  RT=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys; print([r["identifier"] for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and "iOS" in r["identifier"]][-1])')
  FIRST="$DEST"
  xcrun simctl shutdown "$UDID"
  for d in small:iPhone-SE-3rd-generation ipad:iPad-Air-11-inch-M3; do
    ID=$(xcrun simctl create "${d%%:*}" "com.apple.CoreSimulator.SimDeviceType.${d#*:}" "$RT") || { echo "no ${d#*:}"; xcrun simctl list devicetypes | grep -E "iPad|SE" | head -20; continue; }
    xcrun simctl boot "$ID"; xcrun simctl bootstatus "$ID" -b > /dev/null 2>&1
    xcrun simctl openurl "$ID" https://glpcompare.co/iphone-app > /dev/null 2>&1
    DEST="platform=iOS Simulator,id=$ID"
    run "${d%%:*}" WalkTests/testFirstOpenToSeller LookTests/testDark
    xcrun simctl shutdown "$ID"
  done
  DEST="$FIRST"; xcrun simctl boot "$UDID"
fi
if want remind; then
  # Reminders come at ten in the morning, so the phone lives in the time zone where it is closest to that, and each try starts at 9:54.
  Z=$(python3 -c '
import datetime,zoneinfo
now=datetime.datetime.now(datetime.timezone.utc)
zones=["America/New_York","America/Chicago","America/Denver","America/Los_Angeles","America/Anchorage","Pacific/Honolulu","Pacific/Pago_Pago","Etc/GMT+12","Pacific/Auckland","Pacific/Fiji","Pacific/Guadalcanal","Australia/Brisbane","Asia/Tokyo","Asia/Singapore","Asia/Bangkok","Asia/Dhaka","Asia/Karachi","Asia/Dubai","Europe/Istanbul","Europe/Athens","Europe/Berlin","Europe/London","Atlantic/Azores","America/Noronha","America/Sao_Paulo","America/Halifax"]
def off(z): t=now.astimezone(zoneinfo.ZoneInfo(z)); return abs(594-(t.hour*60+t.minute))
print(min(zones,key=off))')
  xcrun simctl shutdown "$UDID"
  sudo systemsetup -setusingnetworktime off > /dev/null 2>&1
  sudo systemsetup -settimezone "$Z" > /dev/null 2>&1; sudo ln -sf "/usr/share/zoneinfo/$Z" /etc/localtime
  echo "reminder: $Z, $(date)"
  xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b > /dev/null 2>&1
  # Removed first, so the phone asks to allow reminders as it does a new person.
  BEFORE='xcrun simctl uninstall "$UDID" co.glpcompare.app; sudo date "$(date +%m%d)0954$(date +%y)" > /dev/null'
  LIMIT=1500 run remind ReminderTests/testReminderToPrices
  BEFORE=""
  sudo sntp -sS time.apple.com > /dev/null 2>&1
fi
if want shots; then run shots StoreTests; fi
if want film; then
  xcrun simctl uninstall "$UDID" co.glpcompare.app 2>/dev/null
  xcrun simctl io "$UDID" recordVideo --codec h264 --force /tmp/film.mov > /tmp/rec.log 2>&1 & REC=$!
  sleep 3
  run film FilmTests
  kill -INT $REC; wait $REC
  # Apple takes a file of 500 MB at most; the review desk sees it at half size.
  avconvert --source /tmp/film.mov --preset Preset1280x720 --output $OUT/film.mp4 --replace > /tmp/conv.log 2>&1 || cp /tmp/film.mov $OUT/film.mov
  ls -la /tmp/film.mov $OUT/film.*; tail -3 /tmp/conv.log
fi
if want ship; then
  rm -rf /tmp/a.xcarchive /tmp/p; mkdir -p /tmp/p/Payload
  xcodebuild archive -project GLPcompare.xcodeproj -scheme GLPcompare -configuration Release -destination 'generic/platform=iOS' -derivedDataPath $DD \
    -archivePath /tmp/a.xcarchive CURRENT_PROJECT_VERSION="$(date -u +%y%m%d%H%M)" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO > /tmp/archive.log 2>&1 \
    || { errors /tmp/archive.log > $OUT/errors.txt; tail -60 /tmp/archive.log > $OUT/build-tail.log; echo "archive failed"; exit 1; }
  cp -R /tmp/a.xcarchive/Products/Applications/GLPcompare.app /tmp/p/Payload/
  (cd /tmp/p && zip -qry "$OUT/GLPcompare.ipa" Payload)
  plutil -p /tmp/p/Payload/GLPcompare.app/Info.plist > $OUT/info.txt
  ls -la $OUT/GLPcompare.ipa
fi
