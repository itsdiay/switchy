import { describe, expect, it } from "vitest";
import { adapterForUrl, selectorsFor } from "../src/adapters";
import { matchWebAdapter } from "../src/hosts";

describe("extension host and adapter matching", () => {
  it("matches Google Meet, Zoom Web, and Teams Web hosts", () => {
    expect(matchWebAdapter("https://meet.google.com/abc-defg-hij")).toBe("meet");
    expect(matchWebAdapter("https://app.zoom.us/wc/123456/join")).toBe("zoom");
    expect(matchWebAdapter("https://zoom.us/wc/join/999")).toBe("zoom");
    expect(matchWebAdapter("https://company.zoom.us/wc/123/start")).toBe("zoom");
    expect(matchWebAdapter("https://teams.microsoft.com/v2/")).toBe("teams");
    expect(matchWebAdapter("https://teams.live.com/_#/conversations")).toBe("teams");
  });

  it("rejects non-call pages and lookalike hosts", () => {
    expect(matchWebAdapter("https://zoom.us/j/123456")).toBeNull();
    expect(matchWebAdapter("https://evilzoom.us/wc/123")).toBeNull();
    expect(matchWebAdapter("https://teams.microsoft.com.example/v2")).toBeNull();
    expect(matchWebAdapter("https://example.com/meet")).toBeNull();
    expect(matchWebAdapter("not a url")).toBeNull();
  });

  it("selects the matching adapter selectors for each web call app", () => {
    expect(adapterForUrl("https://app.zoom.us/wc/42/join")).toBe("zoom");
    expect(selectorsFor("zoom").leave.some((selector) => selector.toLowerCase().includes("leave"))).toBe(true);
    expect(selectorsFor("teams").mic.some((selector) => selector.includes("toggle-mute"))).toBe(true);
    expect(selectorsFor("meet").leave[0]).toContain("Leave call");
  });
});
