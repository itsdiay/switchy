import { describe, expect, it } from "vitest";
import { CAMERA_SELECTORS, LEAVE_SELECTORS, MIC_SELECTORS } from "../src/selectors";

describe("Meet selector fallbacks", () => {
  it("keeps data-is-muted and aria-label ahead of brittle class names", () => {
    expect(MIC_SELECTORS[0]).toContain("data-is-muted");
    expect(MIC_SELECTORS.some((selector) => selector.includes("aria-label"))).toBe(true);
    expect(MIC_SELECTORS.some((selector) => selector.includes("jsname"))).toBe(true);
    expect(CAMERA_SELECTORS.some((selector) => selector.includes("camera"))).toBe(true);
    expect(LEAVE_SELECTORS[0]).toContain("Leave call");
  });
});

