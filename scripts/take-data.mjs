// Puts today's price file and the sellers' logos into the app, for its first open without a connection. Run before a build:
// node ios/scripts/take-data.mjs [address of the price file]
import { copyFileSync, existsSync, mkdirSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
const from = process.argv[2] ?? "https://glpcompare.co/api/app/prices";
const at = (path) => new URL(path, import.meta.url).pathname;
const raw = execFileSync("curl", ["-sSkf", "--compressed", "--max-time", "110", from], { maxBuffer: 1 << 26 });
const file = JSON.parse(raw);
if (file.version !== 1 || file.sellers.length < 300 || !Array.isArray(file.notes)) throw new Error("not the price file");
writeFileSync(at("../Resources/prices.json"), JSON.stringify(file));
const logos = at("../Resources/logos/");
mkdirSync(logos, { recursive: true });
for (const old of readdirSync(logos)) rmSync(logos + old);
let kept = 0;
for (const { slug } of file.sellers) {
  const logo = at(`../../apps/app/public/brand/providers/${slug}.png`);
  if (existsSync(logo)) { copyFileSync(logo, `${logos}logo-${slug}.png`); kept += 1; }
}
console.log(`${file.sellers.length} sellers, ${kept} logos, prices to ${file.checked}, ${(raw.length / 1e6).toFixed(2)} MB`);
