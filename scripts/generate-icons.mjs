#!/usr/bin/env node
// Copies the source artwork without rewriting it. Existing PNGs are preserved;
// missing PNGs are rendered from their SVG.
import { access, copyFile, mkdir, readdir } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { spawnSync } from "node:child_process";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const svgDir = join(root, "assets", "icons", "svg");
const pngDir = join(root, "assets", "icons", "png");
const pluginImg = join(root, "streamdeck-plugin", "com.switchy.controls.sdPlugin", "imgs");
const extensionIcons = join(root, "extension", "icons");

async function exists(path) {
  try {
    await access(path);
    return true;
  } catch {
    return false;
  }
}

const hasRsvg = spawnSync("rsvg-convert", ["--version"], { encoding: "utf8" }).status === 0;

async function rasterize(svgPath, pngPath, size) {
  // Keep committed PNGs when rsvg-convert is not installed (typical on a Mac without librsvg).
  if (!hasRsvg && (await exists(pngPath))) return;
  const result = spawnSync("rsvg-convert", ["-w", String(size), "-h", String(size), "-o", pngPath, svgPath], {
    encoding: "utf8",
  });
  if (result.status !== 0) {
    throw new Error(result.stderr || result.error || `rsvg-convert failed for ${svgPath}`);
  }
}

await mkdir(pngDir, { recursive: true });
await mkdir(join(pluginImg, "actions"), { recursive: true });
await mkdir(join(pluginImg, "plugin"), { recursive: true });
await mkdir(extensionIcons, { recursive: true });

const names = (await readdir(svgDir)).filter((file) => file.endsWith(".svg")).map((file) => file.slice(0, -4));
for (const name of names) {
  const png = join(pngDir, `${name}.png`);
  if (name === "app-icon" || !(await exists(png))) await rasterize(join(svgDir, `${name}.svg`), png, 144);
}

const pluginNames = names.filter(
  (name) => /^(mic|camera|call)-/.test(name) || ["mute-mic-icon", "smart-call-icon"].includes(name),
);
for (const name of pluginNames) {
  await copyFile(join(svgDir, `${name}.svg`), join(pluginImg, "actions", `${name}.svg`));
  await copyFile(join(pngDir, `${name}.png`), join(pluginImg, "actions", `${name}.png`));
}

await copyFile(join(svgDir, "category-icon.svg"), join(pluginImg, "plugin", "category-icon.svg"));
const categoryPng = join(pluginImg, "plugin", "category-icon.png");
if (!(await exists(categoryPng))) await rasterize(join(svgDir, "category-icon.svg"), categoryPng, 28);

// Plugin list icons include high-resolution variants used by Stream Deck.
for (const name of ["plugin-icon", "category-icon", "mute-mic-icon", "smart-call-icon", "camera-icon"]) {
  const targetDir = join(pluginImg, name === "plugin-icon" || name === "category-icon" ? "plugin" : "actions");
  if (name === "plugin-icon" && (await exists(join(svgDir, `${name}.svg`)))) {
    await copyFile(join(svgDir, `${name}.svg`), join(targetDir, `${name}.svg`));
    await copyFile(join(pngDir, `${name}.png`), join(targetDir, `${name}.png`));
  }
  const retina = join(pngDir, `${name}@2x.png`);
  if (await exists(retina)) await copyFile(retina, join(targetDir, `${name}@2x.png`));
}

// 16 and 32 px use the simpler drawing made for small sizes, like the toolbar icons.
for (const size of [16, 32, 48, 128]) {
  const source = size <= 32 ? join(extensionIcons, "connected-small.svg") : join(svgDir, "app-icon.svg");
  if (await exists(source)) await rasterize(source, join(extensionIcons, `icon-${size}.png`), size);
}

console.log(`Copied ${names.length} source icons`);
