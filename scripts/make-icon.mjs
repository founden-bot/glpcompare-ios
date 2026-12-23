// The App Store icon (1024 px, opaque, full bleed: iOS rounds the corners itself) and the mark shown at first open, both drawn from the
// site's own brand mark. Run from the company's workspace: node ios/scripts/make-icon.mjs
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
const sharp = createRequire(new URL("../../apps/app/package.json", import.meta.url))("sharp");
const svg = readFileSync(new URL("../../apps/app/public/brand/icon.svg", import.meta.url), "utf8");
const path = /<path[^>]*\sd="([^"]+)"/.exec(svg)[1];
const icon = `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 64 64"><rect width="64" height="64" fill="#2E90FA"/><g transform="translate(32 32) scale(1.08) translate(-32 -32)"><path fill="#fff" fill-rule="evenodd" d="${path}"/></g></svg>`;
await sharp(Buffer.from(icon), { density: 72 }).resize(1024, 1024).flatten({ background: "#2E90FA" }).removeAlpha().png().toFile(new URL("../Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png", import.meta.url).pathname);
await sharp(Buffer.from(svg), { density: 300 }).resize(156, 156).png().toFile(new URL("../Resources/Assets.xcassets/Mark.imageset/Mark.png", import.meta.url).pathname);
