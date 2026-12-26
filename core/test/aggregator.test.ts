import { describe, expect, it } from "vitest";
import { resolveState } from "../src/aggregator";
import { baseInput } from "./helpers";

describe("state aggregator / priority resolver", () => {
  it("uses system mic fallback when no call is active", () => {
    const snapshot = resolveState(
      baseInput({
        systemMic: { muted: true, method: "mute", available: true },
      }),
    );
    expect(snapshot.status).toBe("idle");
    expect(snapshot.micMode).toBe("system");
    expect(snapshot.keys.mic).toBe("system-muted");
    expect(snapshot.keys.camera).toBe("idle");
    expect(snapshot.keys.smartCall).toBe("join");
  });

  it("lets an incoming FaceTime call take priority for the Smart Call key", () => {
    const snapshot = resolveState(
      baseInput({
        meet: {
          tabId: 1,
          url: "https://meet.google.com/abc-defg-hij",
          title: "Meet",
          inCall: true,
          micMuted: false,
          cameraOff: false,
          updatedAt: 10,
        },
        native: {
          accessibilityTrusted: true,
          incoming: { app: "facetime", label: "FaceTime" },
          active: null,
          updatedAt: 11,
        },
      }),
    );
    expect(snapshot.status).toBe("incoming");
    expect(snapshot.keys.smartCall).toBe("answer");
    expect(snapshot.source).toBe("facetime");
    expect(snapshot.micMode).toBe("call");
    expect(snapshot.keys.mic).toBe("unmuted");
  });

  it("lets an incoming Slack huddle take Smart Call priority over idle join", () => {
    const snapshot = resolveState(
      baseInput({
        native: {
          accessibilityTrusted: true,
          incoming: { app: "slack", label: "Slack huddle" },
          active: null,
          updatedAt: 11,
        },
      }),
    );
    expect(snapshot.status).toBe("incoming");
    expect(snapshot.keys.smartCall).toBe("answer");
    expect(snapshot.appLabel).toBe("Slack");
  });

  it("lets an active call override the system mic fallback", () => {
    const snapshot = resolveState(
      baseInput({
        systemMic: { muted: true, method: "mute", available: true },
        meet: {
          tabId: 3,
          url: "https://meet.google.com/xyz-abcd-efg",
          title: "Design review",
          inCall: true,
          micMuted: false,
          cameraOff: true,
          updatedAt: 20,
        },
        callStartedAt: 1_700_000_000_000 - 65_000,
      }),
    );
    expect(snapshot.status).toBe("in-call");
    expect(snapshot.source).toBe("meet");
    expect(snapshot.micMode).toBe("call");
    expect(snapshot.keys.mic).toBe("unmuted");
    expect(snapshot.keys.camera).toBe("off");
    expect(snapshot.keys.smartCall).toBe("leave");
    expect(snapshot.durationMs).toBe(65_000);
  });

  it("prefers an active native call over Meet", () => {
    const snapshot = resolveState(
      baseInput({
        meet: {
          tabId: 3,
          url: "https://meet.google.com/xyz-abcd-efg",
          title: "Design review",
          inCall: true,
          micMuted: false,
          cameraOff: false,
          updatedAt: 20,
        },
        native: {
          accessibilityTrusted: true,
          incoming: null,
          active: {
            app: "slack",
            micMuted: true,
            cameraOff: false,
            startedAt: 1_700_000_000_000 - 5_000,
            label: "Slack huddle",
          },
          updatedAt: 21,
        },
      }),
    );
    expect(snapshot.source).toBe("slack");
    expect(snapshot.keys.mic).toBe("muted");
    expect(snapshot.keys.smartCall).toBe("leave");
  });

  it("falls back cleanly when the Meet extension disconnects", () => {
    const snapshot = resolveState(
      baseInput({
        meet: null,
        systemMic: { muted: false, method: "mute", available: true },
        health: {
          daemon: true,
          plugin: true,
          extension: false,
          accessibility: true,
          calendar: true,
          watcher: true,
        },
      }),
    );
    expect(snapshot.status).toBe("idle");
    expect(snapshot.source).toBe("system");
    expect(snapshot.keys.smartCall).toBe("join");
    expect(snapshot.health.extension).toBe(false);
  });
});
