// The App Store's pictures: each screen the Mac took (shots/shotN.png, 1320 x 2868) under one large headline on the brand's azure.
// Run from the company's workspace: node ios/scripts/frame.mjs <folder of shots> <folder for the store>
// Headlines name no price and nothing small stands beside them: Apple sent a sister app back for both.
import { createRequire } from "node:module";
import { existsSync, mkdirSync, readdirSync, unlinkSync } from "node:fs";
const sharp = createRequire(new URL("../../apps/app/package.json", import.meta.url))("sharp");
const [from, to] = process.argv.slice(2);
const pictures = [
  ["shot1", ["Know what your", "next refill costs"]],
  ["shot2", ["Every seller for", "your own dose"]],
  ["shot3", ["See what a plan", "commits you to"]],
  ["shot4", ["See what the", "next dose costs"]],
  ["shot5", ["Keep track of", "what you spend"]],
  ["shot6", ["Be reminded", "before each refill"]],
];
const W = 1320, H = 2868, wide = 1040, top = 552, round = 112;
mkdirSync(to, { recursive: true });
for (const old of readdirSync(to)) if (/^store-\d\.png$/.test(old)) unlinkSync(`${to}/${old}`);
for (const [i, [name, lines]] of pictures.entries()) {
  const file = `${from}/${name}.png`;
  if (!existsSync(file)) { console.log("missing", name); process.exitCode = 1; continue; }
  const tall = Math.round((wide * H) / W);
  const mask = Buffer.from(`<svg width="${wide}" height="${tall}"><rect width="${wide}" height="${tall}" rx="${round}" fill="#fff"/></svg>`);
  const screen = await sharp(file).resize(wide, tall).composite([{ input: mask, blend: "dest-in" }]).png().toBuffer();
  const shown = await sharp(screen).extract({ left: 0, top: 0, width: wide, height: Math.min(tall, H - top) }).toBuffer();
  const words = lines.map((line, n) => `<text x="${W / 2}" y="${236 + n * 146}" text-anchor="middle" font-family="Avenir Next, Helvetica Neue, sans-serif" font-size="126" font-weight="700" letter-spacing="-2" fill="#fff">${line}</text>`).join("");
  const page = Buffer.from(`<svg width="${W}" height="${H}"><rect width="${W}" height="${H}" fill="#2E90FA"/>${words}<rect x="${(W - wide) / 2 - 10}" y="${top - 10}" width="${wide + 20}" height="${tall + 20}" rx="${round + 10}" fill="#0B1B33"/></svg>`);
  await sharp(page).composite([{ input: shown, left: (W - wide) / 2, top }]).flatten({ background: "#2E90FA" }).removeAlpha().png().toFile(`${to}/store-${i + 1}.png`);
  console.log("framed", name);
}
