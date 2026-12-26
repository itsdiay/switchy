import { describe, expect, it } from "vitest";
import { DEFAULT_SETTINGS } from "@switchy/protocol";
import { mergeSettings, normalizeSettings } from "../src/settings";

describe("settings normalize", () => {
  it("defaults defaultCallApp to Google Meet and enables every call app", () => {
    const settings = normalizeSettings({});
    expect(settings.defaultCallApp).toBe("meet");
    expect(settings.sources.zoom).toBe(true);
    expect(settings.sources.discord).toBe(true);
    expect(settings.sources.telegram).toBe(true);
    expect(settings.sources.whatsapp).toBe(true);
    expect(settings.sources.teams).toBe(true);
  });

  it("keeps a valid defaultCallApp and rejects an unknown value", () => {
    expect(normalizeSettings({ defaultCallApp: "discord" }).defaultCallApp).toBe("discord");
    expect(normalizeSettings({ defaultCallApp: "webex" as never }).defaultCallApp).toBe("meet");
  });

  it("shows the call start banner until it is switched off, and keeps that choice", () => {
    expect(normalizeSettings({}).callStartBanner).toBe(true);
    const off = mergeSettings(DEFAULT_SETTINGS, { callStartBanner: false });
    expect(mergeSettings(off, { defaultCallApp: "zoom" }).callStartBanner).toBe(false);
    expect(normalizeSettings(JSON.parse(JSON.stringify(off))).callStartBanner).toBe(false);
  });

  it("merges a partial source toggle without dropping the other apps", () => {
    const merged = mergeSettings(DEFAULT_SETTINGS, { sources: { zoom: false } as never });
    expect(merged.sources.zoom).toBe(false);
    expect(merged.sources.meet).toBe(true);
    expect(merged.sources.teams).toBe(true);
    expect(merged.defaultCallApp).toBe("meet");
  });
});
