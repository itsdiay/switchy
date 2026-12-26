import { describe, expect, it } from "vitest";
import { DEFAULT_SETTINGS } from "@calldeck/protocol";
import { joinMeeting } from "../src/calendar/join";

describe("join meeting fallback", () => {
  it("opens a new Google Meet when calendar is disabled", async () => {
    const opened: string[] = [];
    const result = await joinMeeting({
      settings: {
        ...DEFAULT_SETTINGS,
        sources: { ...DEFAULT_SETTINGS.sources, calendar: false },
      },
      now: Date.now(),
      opener: async (url) => {
        opened.push(url);
      },
    });
    expect(result.fallback).toBe(true);
    expect(result.url).toBe("https://meet.google.com/new");
    expect(opened).toEqual(["https://meet.google.com/new"]);
  });
});
