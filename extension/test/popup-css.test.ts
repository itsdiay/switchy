import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

describe("popup styles", () => {
  it("defines every CSS custom property used by the popup", () => {
    const css = readFileSync(new URL("../popup.css", import.meta.url), "utf8");
    const defined = new Set([...css.matchAll(/(--[\w-]+)\s*:/g)].map((match) => match[1]));
    const used = [...css.matchAll(/var\(\s*(--[\w-]+)/g)].map((match) => match[1]);
    expect(used.filter((name) => !defined.has(name))).toEqual([]);
  });
});
