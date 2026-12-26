#!/usr/bin/env node
import { mkdir } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import * as esbuild from "esbuild";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const outdir = join(root, "extension", "dist");
await mkdir(outdir, { recursive: true });

await esbuild.build({
  entryPoints: [join(root, "extension", "src", "background.ts")],
  outfile: join(outdir, "background.js"),
  bundle: true,
  platform: "browser",
  format: "esm",
  target: "chrome116",
  sourcemap: true,
});

await esbuild.build({
  entryPoints: [join(root, "extension", "src", "content.ts")],
  outfile: join(outdir, "content.js"),
  bundle: true,
  platform: "browser",
  format: "iife",
  target: "chrome116",
  sourcemap: true,
});

await esbuild.build({
  entryPoints: {
    popup: join(root, "extension", "src", "popup-page.ts"),
    panel: join(root, "extension", "src", "panel.ts"),
  },
  outdir,
  bundle: true,
  loader: { ".css": "text" },
  platform: "browser",
  format: "iife",
  target: "chrome116",
  sourcemap: true,
});
