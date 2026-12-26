#!/usr/bin/env node
import { mkdir, writeFile, copyFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { spawnSync } from "node:child_process";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const svgDir = join(root, "assets", "icons", "svg");
const pngDir = join(root, "assets", "icons", "png");
const pluginImg = join(root, "streamdeck-plugin", "com.calldeck.controls.sdPlugin", "imgs");
const extensionIcons = join(root, "extension", "icons");

const BG = "#111318";
const FG = "#F4F6FA";
const MUTED = "#FF453A";
const SYSTEM = "#FF9F0A";
const ANSWER = "#30D158";
const IDLE = "#636366";
const OFFLINE = "#3A3A3C";

function svgWrap(body, bg = BG) {
  return `<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="144" height="144" viewBox="0 0 144 144" fill="none">
  <rect width="144" height="144" rx="28" fill="${bg}"/>
  ${body}
</svg>
`;
}

function micGlyph(color) {
  return `
    <rect x="58" y="28" width="28" height="50" rx="14" fill="${color}"/>
    <path d="M42 70c0 16.6 13.4 30 30 30s30-13.4 30-30" stroke="${color}" stroke-width="8" stroke-linecap="round"/>
    <path d="M72 100v16" stroke="${color}" stroke-width="8" stroke-linecap="round"/>
    <path d="M54 116h36" stroke="${color}" stroke-width="8" stroke-linecap="round"/>
  `;
}

function cameraGlyph(color) {
  return `
    <rect x="28" y="46" width="62" height="52" rx="12" fill="${color}"/>
    <path d="M94 62l24-12v44L94 82V62z" fill="${color}"/>
  `;
}

const icons = {
  "mic-unmuted": svgWrap(micGlyph(FG)),
  "mic-muted": svgWrap(`${micGlyph(MUTED)}<path d="M40 40l64 64" stroke="${MUTED}" stroke-width="10" stroke-linecap="round"/>`),
  "mic-system-muted": svgWrap(
    `${micGlyph(SYSTEM)}<path d="M40 40l64 64" stroke="${SYSTEM}" stroke-width="10" stroke-linecap="round"/>
     <rect x="96" y="18" width="32" height="18" rx="6" fill="${SYSTEM}"/>
     <text x="112" y="31" text-anchor="middle" font-family="Helvetica, Arial, sans-serif" font-size="11" font-weight="700" fill="#111318">SYS</text>`,
  ),
  "mic-offline": svgWrap(micGlyph(OFFLINE), "#1C1C1E"),
  "camera-on": svgWrap(cameraGlyph(FG)),
  "camera-off": svgWrap(`${cameraGlyph(MUTED)}<path d="M36 36l72 72" stroke="${MUTED}" stroke-width="10" stroke-linecap="round"/>`),
  "camera-idle": svgWrap(cameraGlyph(IDLE), "#1C1C1E"),
  "camera-offline": svgWrap(cameraGlyph(OFFLINE), "#1C1C1E"),
  "call-join": svgWrap(`
    <circle cx="72" cy="64" r="28" stroke="${FG}" stroke-width="8"/>
    <path d="M72 50v28M58 64h28" stroke="${FG}" stroke-width="8" stroke-linecap="round"/>
  `),
  "call-answer": svgWrap(
    `<path d="M50 46c-8 10-8 24 2 36l8 8c4 4 10 4 14 1l6-5c3-2 7-2 10 1l12 12c3 3 3 8 0 11l-8 8c-10 10-28 8-44-8S28 70 38 60l8-8c3-3 8-3 11 0l7 7c3 3 3 7 1 10l-5 6c-3 4-3 10 1 14" fill="${ANSWER}"/>`,
    "#0E2A18",
  ),
  "call-leave": svgWrap(
    `<g transform="rotate(135 72 72)">
       <path d="M50 46c-8 10-8 24 2 36l8 8c4 4 10 4 14 1l6-5c3-2 7-2 10 1l12 12c3 3 3 8 0 11l-8 8c-10 10-28 8-44-8S28 70 38 60l8-8c3-3 8-3 11 0l7 7c3 3 3 7 1 10l-5 6c-3 4-3 10 1 14" fill="${MUTED}"/>
     </g>`,
  ),
  "call-offline": svgWrap(`<circle cx="72" cy="72" r="26" stroke="${OFFLINE}" stroke-width="8"/>`, "#1C1C1E"),
  "mute-mic-icon": svgWrap(micGlyph(FG)),
  "smart-call-icon": svgWrap(`<circle cx="72" cy="64" r="28" stroke="${FG}" stroke-width="8"/><path d="M72 50v28M58 64h28" stroke="${FG}" stroke-width="8" stroke-linecap="round"/>`),
  "camera-icon": svgWrap(cameraGlyph(FG)),
  marketplace: svgWrap(`
    <rect x="58" y="28" width="28" height="50" rx="14" fill="${FG}"/>
    <path d="M42 70c0 16.6 13.4 30 30 30s30-13.4 30-30" stroke="${FG}" stroke-width="8" stroke-linecap="round"/>
  `),
  "category-icon": svgWrap(micGlyph(FG)),
  "app-icon": svgWrap(`
    <rect x="58" y="28" width="28" height="50" rx="14" fill="${FG}"/>
    <path d="M42 70c0 16.6 13.4 30 30 30s30-13.4 30-30" stroke="${FG}" stroke-width="8" stroke-linecap="round"/>
    <path d="M72 100v16" stroke="${FG}" stroke-width="8" stroke-linecap="round"/>
  `),
};

function rasterize(svgPath, pngPath, size) {
  const result = spawnSync("rsvg-convert", ["-w", String(size), "-h", String(size), "-o", pngPath, svgPath], {
    encoding: "utf8",
  });
  if (result.status !== 0) {
    throw new Error(result.stderr || `rsvg-convert failed for ${svgPath}`);
  }
}

await mkdir(svgDir, { recursive: true });
await mkdir(pngDir, { recursive: true });
await mkdir(join(pluginImg, "actions"), { recursive: true });
await mkdir(join(pluginImg, "plugin"), { recursive: true });
await mkdir(extensionIcons, { recursive: true });

for (const [name, svg] of Object.entries(icons)) {
  const svgPath = join(svgDir, `${name}.svg`);
  await writeFile(svgPath, svg);
  rasterize(svgPath, join(pngDir, `${name}.png`), 144);
}

const pluginActionNames = [
  "mic-unmuted",
  "mic-muted",
  "mic-system-muted",
  "mic-offline",
  "camera-on",
  "camera-off",
  "camera-idle",
  "camera-offline",
  "call-join",
  "call-answer",
  "call-leave",
  "call-offline",
  "mute-mic-icon",
  "smart-call-icon",
  "camera-icon",
];

for (const name of pluginActionNames) {
  await copyFile(join(svgDir, `${name}.svg`), join(pluginImg, "actions", `${name}.svg`));
  await copyFile(join(pngDir, `${name}.png`), join(pluginImg, "actions", `${name}.png`));
}

await copyFile(join(svgDir, "marketplace.svg"), join(pluginImg, "plugin", "marketplace.svg"));
await copyFile(join(pngDir, "marketplace.png"), join(pluginImg, "plugin", "marketplace.png"));
rasterize(join(svgDir, "category-icon.svg"), join(pluginImg, "plugin", "category-icon.png"), 28);
await copyFile(join(svgDir, "category-icon.svg"), join(pluginImg, "plugin", "category-icon.svg"));

for (const size of [16, 32, 48, 128]) {
  rasterize(join(svgDir, "app-icon.svg"), join(extensionIcons, `icon-${size}.png`), size);
}

console.log(`Generated ${Object.keys(icons).length} placeholder icons`);
