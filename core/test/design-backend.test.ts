import { describe, expect, it } from "vitest";
import { DEFAULT_SETTINGS, smartCallAssetName, type MeetingCandidate } from "@switchy/protocol";
import { resolveState } from "../src/aggregator";
import { mergeSettings } from "../src/settings";
import { baseInput } from "./helpers";

const now = 1_700_000_000_000;
const meeting: MeetingCandidate = {
  id: "1",
  title: "Design review",
  startMs: now + 8 * 60_000,
  endMs: now + 38 * 60_000,
  calendar: "Work",
  url: "https://meet.google.com/abc-defg-hij",
  provider: "meet",
};

describe("design handoff backend", () => {
  it("shows Join for a calendar meeting and Start when there is none", () => {
    expect(resolveState(baseInput({ nextMeeting: meeting })).smartCall).toBe("join");
    const start = resolveState(baseInput({ settings: { ...DEFAULT_SETTINGS, defaultCallApp: "zoom" } }));
    expect(start.smartCall).toBe("start");
    expect(smartCallAssetName(start.smartCall, start)).toBe("call-start-zoom");
    const disabled = resolveState(
      baseInput({
        nextMeeting: meeting,
        settings: { ...DEFAULT_SETTINGS, sources: { ...DEFAULT_SETTINGS.sources, calendar: false } },
      }),
    );
    expect(disabled.smartCall).toBe("start");
  });

  it("reports incoming and active iPhone calls without a camera", () => {
    const incoming = resolveState(
      baseInput({
        native: {
          accessibilityTrusted: true,
          incoming: { app: "facetime", label: "iPhone Call", via: "iphone", caller: "Maya Chen" },
          active: null,
          updatedAt: now,
        },
      }),
    );
    expect(incoming.via).toBe("iphone");
    expect(incoming.appLabel).toBe("iPhone call");
    expect(incoming.callTitle).toBe("Maya Chen");
    expect(incoming.cameraAvailable).toBe(false);
    expect(smartCallAssetName("answer", incoming)).toBe("call-answer-facetime");

    const active = resolveState(
      baseInput({
        native: {
          accessibilityTrusted: true,
          incoming: null,
          active: {
            app: "facetime",
            label: "iPhone Call",
            via: "iphone",
            micMuted: false,
            cameraOff: true,
            startedAt: now - 1000,
          },
          updatedAt: now,
        },
      }),
    );
    expect(active.via).toBe("iphone");
    expect(active.callLocation).toBe("desktop");
    expect(active.callTitle).toBe("iPhone call");
    expect(active.keys.camera).toBe("idle");
  });

  it("distinguishes web and desktop calls and reports their titles", () => {
    const web = resolveState(
      baseInput({
        meet: {
          app: "zoom",
          tabId: 1,
          url: "https://app.zoom.us/wc/123/join",
          title: "Design review | Zoom",
          inCall: true,
          micMuted: false,
          cameraOff: false,
          updatedAt: now,
        },
      }),
    );
    expect(web.callLocation).toBe("web");
    expect(web.callTitle).toBe("Design review");

    const desktop = resolveState(
      baseInput({
        native: {
          accessibilityTrusted: true,
          incoming: null,
          active: { app: "zoom", label: "Zoom", micMuted: false, cameraOff: false, startedAt: now },
          updatedAt: now,
        },
      }),
    );
    expect(desktop.callLocation).toBe("desktop");
    expect(desktop.callTitle).toBe("Zoom");
  });

  it("provides the new preview scenes", () => {
    const scenes = [
      "start",
      "incoming-discord",
      "incoming-telegram",
      "incoming-whatsapp",
      "incoming-teams",
      "incoming-iphone",
      "incoming-meet",
    ] as const;
    for (const previewScene of scenes) {
      const snapshot = resolveState(
        baseInput({ settings: { ...DEFAULT_SETTINGS, previewKeyStates: true, previewScene } }),
      );
      expect(snapshot.preview).toBe(true);
      expect(snapshot.smartCall).toBe(previewScene === "start" ? "start" : "answer");
      if (previewScene === "incoming-iphone") expect(snapshot.via).toBe("iphone");
    }
  });

  it("moves the default call app to the first enabled app", () => {
    const merged = mergeSettings(DEFAULT_SETTINGS, {
      sources: { ...DEFAULT_SETTINGS.sources, meet: false },
    });
    expect(merged.defaultCallApp).toBe("zoom");
  });
});
