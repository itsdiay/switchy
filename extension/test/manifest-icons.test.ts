import { existsSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");

describe("extension icons", () => {
  it("sets Switchy logo icons for the extensions page and toolbar", () => {
    const manifest = JSON.parse(readFileSync(join(root, "manifest.json"), "utf8")) as {
      icons: Record<string, string>;
      action: { default_icon: Record<string, string> };
    };
    for (const size of ["16", "32", "48", "128"]) {
      expect(manifest.icons[size]).toBe(`icons/icon-${size}.png`);
      expect(existsSync(join(root, manifest.icons[size]))).toBe(true);
    }
    for (const size of ["16", "32", "48", "128"]) {
      expect(manifest.action.default_icon[size]).toMatch(/icons\/.+\.png$/);
      expect(existsSync(join(root, manifest.action.default_icon[size]))).toBe(true);
    }
  });
});
