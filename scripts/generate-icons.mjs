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

function rasterize(svgPath, pngPath, size) {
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
  if (!(await exists(png))) rasterize(join(svgDir, `${name}.svg`), png, 144);
}

const pluginNames = names.filter(
  (name) => /^(mic|camera|call)-/.test(name) || ["mute-mic-icon", "smart-call-icon"].includes(name),
);
for (const name of pluginNames) {
  await copyFile(join(svgDir, `${name}.svg`), join(pluginImg, "actions", `${name}.svg`));
  await copyFile(join(pngDir, `${name}.png`), join(pluginImg, "actions", `${name}.png`));
}

for (const name of ["marketplace", "category-icon"]) {
  if (!(await exists(join(svgDir, `${name}.svg`)))) continue;
  await copyFile(join(svgDir, `${name}.svg`), join(pluginImg, "plugin", `${name}.svg`));
  const target = join(pluginImg, "plugin", `${name}.png`);
  if (name === "marketplace") await copyFile(join(pngDir, `${name}.png`), target);
  else if (!(await exists(target))) rasterize(join(svgDir, `${name}.svg`), target, 28);
}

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

for (const size of [16, 32, 48, 128]) {
  const target = join(extensionIcons, `icon-${size}.png`);
  if (!(await exists(target)) && (await exists(join(svgDir, "app-icon.svg")))) {
    rasterize(join(svgDir, "app-icon.svg"), target, size);
  }
}

console.log(`Copied ${names.length} source icons`);
