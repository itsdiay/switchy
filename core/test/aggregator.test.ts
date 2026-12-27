import { describe, expect, it } from "vitest";
import { DEFAULT_SETTINGS } from "@switchy/protocol";
import { resolveState } from "../src/aggregator";
import { baseInput } from "./helpers";

describe("state aggregator / priority resolver", () => {
  it("shows the starting mute state instead of the system mic when no call is active", () => {
    const snapshot = resolveState(
      baseInput({
        systemMic: { muted: true, method: "mute", available: true },
        settings: { preferredStartMuted: true } as never,
      }),
    );
    expect(snapshot.status).toBe("idle");
    expect(snapshot.micMode).toBe("start");
    expect(snapshot.keys.mic).toBe("muted");
    expect(snapshot.keys.camera).toBe("on");
    expect(snapshot.cameraAvailable).toBe(false);
    const off = resolveState(baseInput({ settings: { ...DEFAULT_SETTINGS, preferredStartCameraOff: true } }));
    expect(off.keys.camera).toBe("off");
    expect(snapshot.keys.smartCall).toBe("start");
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

  it("lets incoming Zoom, Discord, Telegram, WhatsApp, and Teams take Smart Call priority", () => {
    for (const app of ["zoom", "discord", "telegram", "whatsapp", "teams"] as const) {
      const snapshot = resolveState(
        baseInput({
          meet: {
            app: "meet",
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
            incoming: { app, label: app },
            active: null,
            updatedAt: 11,
          },
        }),
      );
      expect(snapshot.status).toBe("incoming");
      expect(snapshot.keys.smartCall).toBe("answer");
      expect(snapshot.source).toBe(app);
      expect(snapshot.micMode).toBe("call");
    }
  });

  it("ignores an incoming call when that app source is disabled", () => {
    const snapshot = resolveState(
      baseInput({
        settings: {
          ...baseInput().settings,
          sources: { ...baseInput().settings.sources, discord: false },
        },
        native: {
          accessibilityTrusted: true,
          incoming: { app: "discord", label: "Discord" },
          active: null,
          updatedAt: 11,
        },
      }),
    );
    expect(snapshot.status).toBe("idle");
    expect(snapshot.keys.smartCall).toBe("start");
    expect(snapshot.source).toBe("none");
  });

  it("lets an active Discord call override the system mic fallback", () => {
    const snapshot = resolveState(
      baseInput({
        systemMic: { muted: true, method: "mute", available: true },
        native: {
          accessibilityTrusted: true,
          incoming: null,
          active: {
            app: "discord",
            micMuted: true,
            cameraOff: false,
            startedAt: 1_700_000_000_000 - 8_000,
            label: "Discord",
          },
          updatedAt: 21,
        },
      }),
    );
    expect(snapshot.status).toBe("in-call");
    expect(snapshot.source).toBe("discord");
    expect(snapshot.appLabel).toBe("Discord");
    expect(snapshot.keys.mic).toBe("muted");
    expect(snapshot.keys.smartCall).toBe("leave");
  });

  it("treats an in-call Zoom Web or Teams Web tab as the active browser call", () => {
    const zoom = resolveState(
      baseInput({
        meet: {
          app: "zoom",
          tabId: 9,
          url: "https://app.zoom.us/wc/123/join",
          title: "Zoom",
          inCall: true,
          micMuted: false,
          cameraOff: true,
          updatedAt: 30,
        },
        callStartedAt: 1_700_000_000_000 - 12_000,
      }),
    );
    expect(zoom.source).toBe("zoom");
    expect(zoom.appLabel).toBe("Zoom");
    expect(zoom.keys.camera).toBe("off");
    expect(zoom.keys.smartCall).toBe("leave");

    const teams = resolveState(
      baseInput({
        meet: {
          app: "teams",
          tabId: 4,
          url: "https://teams.microsoft.com/v2/",
          title: "Teams",
          inCall: true,
          micMuted: true,
          cameraOff: false,
          updatedAt: 31,
        },
      }),
    );
    expect(teams.source).toBe("teams");
    expect(teams.appLabel).toBe("Microsoft Teams");
    expect(teams.keys.mic).toBe("muted");
  });

  it("ignores Zoom Web when the Zoom source toggle is off", () => {
    const snapshot = resolveState(
      baseInput({
        settings: {
          ...baseInput().settings,
          sources: { ...baseInput().settings.sources, zoom: false },
        },
        meet: {
          app: "zoom",
          tabId: 9,
          url: "https://company.zoom.us/wc/join/123",
          title: "Zoom",
          inCall: true,
          micMuted: false,
          cameraOff: false,
          updatedAt: 30,
        },
      }),
    );
    expect(snapshot.status).toBe("idle");
    expect(snapshot.source).toBe("none");
  });

  it("prefers an active native Teams call over Teams Web", () => {
    const snapshot = resolveState(
      baseInput({
        meet: {
          app: "teams",
          tabId: 4,
          url: "https://teams.live.com/v2/",
          title: "Teams",
          inCall: true,
          micMuted: false,
          cameraOff: false,
          updatedAt: 20,
        },
        native: {
          accessibilityTrusted: true,
          incoming: null,
          active: {
            app: "teams",
            micMuted: true,
            cameraOff: true,
            startedAt: 1_700_000_000_000 - 3_000,
            label: "Microsoft Teams",
          },
          updatedAt: 21,
        },
      }),
    );
    expect(snapshot.source).toBe("teams");
    expect(snapshot.keys.mic).toBe("muted");
    expect(snapshot.keys.camera).toBe("off");
  });

  it("reads lobby mic and camera without treating the tab as an active call", () => {
    const snapshot = resolveState(
      baseInput({
        meet: {
          tabId: 7,
          url: "https://meet.google.com/abc-defg-hij",
          title: "Standup",
          inCall: false,
          lobby: true,
          micMuted: true,
          cameraOff: true,
          updatedAt: 20,
        },
        tabs: [{ tabId: 7, app: "meet", title: "Standup", status: "lobby" }],
      }),
    );
    expect(snapshot.status).toBe("idle");
    expect(snapshot.startedAt).toBeNull();
    expect(snapshot.durationMs).toBeNull();
    expect(snapshot.micMode).toBe("call");
    expect(snapshot.micMuted).toBe(true);
    expect(snapshot.cameraOff).toBe(true);
    expect(snapshot.cameraAvailable).toBe(true);
    expect(snapshot.keys.mic).toBe("muted");
    expect(snapshot.keys.camera).toBe("off");
    expect(snapshot.keys.smartCall).toBe("join");
    expect(snapshot.source).toBe("meet");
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
    expect(snapshot.source).toBe("none");
    expect(snapshot.keys.smartCall).toBe("start");
    expect(snapshot.health.extension).toBe(false);
  });

  it("lists open apps and tabs, busiest first, without switched-off sources", () => {
    const { detected } = resolveState(
      baseInput({
        native: {
          accessibilityTrusted: true,
          incoming: { app: "facetime", label: "FaceTime" },
          active: null,
          running: ["slack", "discord", "whatsapp"],
          updatedAt: 1,
        },
        tabs: [
          { tabId: 1, app: "meet", title: "Meet - abc-defg-hij", status: "idle" },
          { tabId: 2, app: "zoom", title: "Weekly sync - Zoom", status: "in-call" },
        ],
        settings: { sources: { discord: false } } as never,
      }),
    );
    expect(detected).toEqual({
      apps: [
        { app: "facetime", status: "incoming" },
        { app: "slack", status: "idle" },
        { app: "whatsapp", status: "idle" },
      ],
      tabs: [
        { tabId: 2, app: "zoom", title: "Weekly sync", status: "in-call" },
        { tabId: 1, app: "meet", title: "Meet - abc-defg-hij", status: "idle" },
      ],
    });
  });
});
