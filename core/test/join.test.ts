import { describe, expect, it } from "vitest";
import { DEFAULT_CALL_APPS, DEFAULT_SETTINGS, type DefaultCallApp } from "@switchy/protocol";
import { joinMeeting } from "../src/calendar/join";
import { defaultCallLaunch } from "../src/launch/default-call";

const EXPECTED_FALLBACK: Record<DefaultCallApp, { url: string; provider: string }> = {
  meet: { url: "https://meet.google.com/new", provider: "meet" },
  zoom: { url: "zoommtg://zoom.us/start?action=start", provider: "zoom" },
  facetime: { url: "facetime://", provider: "facetime" },
  slack: { url: "slack://open", provider: "slack" },
  discord: { url: "discord://-/channels/@me", provider: "discord" },
  teams: { url: "msteams://", provider: "teams" },
  whatsapp: { url: "whatsapp://", provider: "whatsapp" },
  telegram: { url: "tg://", provider: "telegram" },
};

describe("join meeting fallback", () => {
  it("opens a new Google Meet when calendar is disabled", async () => {
    const opened: string[] = [];
    const result = await joinMeeting({
      settings: {
        ...DEFAULT_SETTINGS,
        sources: { ...DEFAULT_SETTINGS.sources, calendar: false },
      },
      readMeeting: () => null,
      opener: async (url) => {
        opened.push(url);
      },
    });
    expect(result.fallback).toBe(true);
    expect(result.url).toBe("https://meet.google.com/new");
    expect(opened).toEqual(["https://meet.google.com/new"]);
  });

  it("launches the configured defaultCallApp when no calendar meeting is found", async () => {
    for (const app of DEFAULT_CALL_APPS) {
      const opened: Array<{ url: string; provider: string }> = [];
      const result = await joinMeeting({
        settings: {
          ...DEFAULT_SETTINGS,
          defaultCallApp: app,
          sources: { ...DEFAULT_SETTINGS.sources, calendar: false },
        },
        readMeeting: () => null,
        opener: async (url, options) => {
          opened.push({ url, provider: String(options.provider) });
        },
      });
      expect(result.fallback).toBe(true);
      expect(result.url).toBe(EXPECTED_FALLBACK[app].url);
      expect(result.provider).toBe(EXPECTED_FALLBACK[app].provider);
      expect(opened).toEqual([{ url: EXPECTED_FALLBACK[app].url, provider: EXPECTED_FALLBACK[app].provider }]);
    }
  });

  it("falls back to Google Meet when defaultCallApp is missing or invalid", async () => {
    expect(defaultCallLaunch(undefined).url).toBe("https://meet.google.com/new");
    expect(defaultCallLaunch("webex").app).toBe("meet");

    const opened: string[] = [];
    const result = await joinMeeting({
      settings: {
        ...DEFAULT_SETTINGS,
        defaultCallApp: "not-an-app" as DefaultCallApp,
        sources: { ...DEFAULT_SETTINGS.sources, calendar: false },
      },
      readMeeting: () => null,
      opener: async (url) => {
        opened.push(url);
      },
    });
    expect(result.url).toBe("https://meet.google.com/new");
    expect(opened).toEqual(["https://meet.google.com/new"]);
  });
});
