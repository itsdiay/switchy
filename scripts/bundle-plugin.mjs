#!/usr/bin/env node
import { cp, mkdir, readdir } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import * as esbuild from "esbuild";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const pluginDir = join(root, "streamdeck-plugin", "com.switchy.controls.sdPlugin");
const outdir = join(pluginDir, "bin");
await mkdir(outdir, { recursive: true });
await mkdir(join(pluginDir, "imgs", "actions"), { recursive: true });

await esbuild.build({
  entryPoints: [join(root, "streamdeck-plugin", "src", "plugin.ts")],
  outfile: join(outdir, "plugin.js"),
  bundle: true,
  platform: "node",
  format: "esm",
  target: "node24",
  sourcemap: true,
  banner: {
    js: "import { createRequire } from 'node:module'; const require = createRequire(import.meta.url);",
  },
});

const actionAssets = (await readdir(join(root, "assets", "icons", "svg")))
  .filter((file) => file.endsWith(".svg"))
  .map((file) => file.slice(0, -4))
  .filter((name) => /^(mic|camera|call)-/.test(name) || ["mute-mic-icon", "smart-call-icon"].includes(name));
for (const name of actionAssets) {
  await cp(join(root, "assets", "icons", "svg", `${name}.svg`), join(pluginDir, "imgs", "actions", `${name}.svg`));
  await cp(join(root, "assets", "icons", "png", `${name}.png`), join(pluginDir, "imgs", "actions", `${name}.png`));
}
