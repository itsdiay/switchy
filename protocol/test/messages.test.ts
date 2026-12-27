import { describe, expect, it } from "vitest";
import {
  commandMessage,
  encodeMessage,
  helloMessage,
  meetStateMessage,
  parseMessage,
  PROTOCOL_VERSION,
} from "../src/index";

describe("extension and bridge message protocol", () => {
  it("round-trips a hello message", () => {
    const encoded = encodeMessage(helloMessage("extension", "local-token", "meet-tab"));
    const parsed = parseMessage(encoded);
    expect(parsed.type).toBe("hello");
    if (parsed.type !== "hello") return;
    expect(parsed.role).toBe("extension");
    expect(parsed.token).toBe("local-token");
    expect(parsed.clientId).toBe("meet-tab");
    expect(parsed.v).toBe(PROTOCOL_VERSION);
  });

  it("accepts a live Meet state payload", () => {
    const encoded = encodeMessage(
      meetStateMessage({
        tabId: 12,
        url: "https://meet.google.com/abc-defg-hij",
        title: "Standup",
        inCall: true,
        micMuted: true,
        cameraOff: false,
        updatedAt: 1_700_000_000_000,
      }),
    );
    const parsed = parseMessage(encoded);
    expect(parsed.type).toBe("meet.state");
    if (parsed.type !== "meet.state" || parsed.state === null) {
      throw new Error("expected meet state");
    }
    expect(parsed.state.micMuted).toBe(true);
    expect(parsed.state.inCall).toBe(true);
  });

  it("accepts a lobby Meet state and a join command", () => {
    const state = parseMessage(
      encodeMessage(
        meetStateMessage({
          tabId: 12,
          url: "https://meet.google.com/abc-defg-hij",
          title: "Standup",
          inCall: false,
          lobby: true,
          micMuted: true,
          cameraOff: false,
          updatedAt: 1_700_000_000_000,
        }),
      ),
    );
    expect(state.type).toBe("meet.state");
    if (state.type !== "meet.state" || state.state === null) throw new Error("expected lobby state");
    expect(state.state.inCall).toBe(false);
    expect(state.state.lobby).toBe(true);

    const command = parseMessage(JSON.stringify({ v: PROTOCOL_VERSION, type: "meet.command", command: "join" }));
    expect(command).toMatchObject({ type: "meet.command", command: "join" });
  });

  it("accepts a cleared Meet state when the tab leaves", () => {
    const parsed = parseMessage(encodeMessage(meetStateMessage(null)));
    expect(parsed.type).toBe("meet.state");
    if (parsed.type !== "meet.state") return;
    expect(parsed.state).toBeNull();
  });

  it("rejects unknown protocol versions", () => {
    expect(() =>
      parseMessage(JSON.stringify({ v: 99, type: "hello", role: "plugin", token: "x" })),
    ).toThrow(/Unsupported protocol version/);
  });

  it("rejects malformed Meet payloads", () => {
    expect(() =>
      parseMessage(
        JSON.stringify({
          v: PROTOCOL_VERSION,
          type: "meet.state",
          state: { tabId: "nope", inCall: true },
        }),
      ),
    ).toThrow(/meet.state payload is invalid/);
  });

  it("parses Stream Deck and menu bar commands", () => {
    const parsed = parseMessage(encodeMessage(commandMessage("toggleMic")));
    expect(parsed.type).toBe("command");
    if (parsed.type !== "command") return;
    expect(parsed.command).toBe("toggleMic");
  });

  it("rejects unknown commands", () => {
    expect(() =>
      parseMessage(JSON.stringify({ v: PROTOCOL_VERSION, type: "command", command: "explode" })),
    ).toThrow(/command is invalid/);
  });

  it("accepts Zoom Web and Teams Web state payloads", () => {
    const zoom = parseMessage(
      JSON.stringify({
        v: PROTOCOL_VERSION,
        type: "meet.state",
        state: {
          app: "zoom",
          tabId: 3,
          url: "https://app.zoom.us/wc/123/join",
          title: "Zoom",
          inCall: true,
          micMuted: false,
          cameraOff: true,
          updatedAt: 1_700_000_000_000,
        },
      }),
    );
    expect(zoom.type).toBe("meet.state");
    if (zoom.type !== "meet.state" || zoom.state === null) throw new Error("expected zoom state");
    expect(zoom.state.app).toBe("zoom");

    const teams = parseMessage(
      JSON.stringify({
        v: PROTOCOL_VERSION,
        type: "web.state",
        state: {
          app: "teams",
          tabId: 4,
          url: "https://teams.live.com/v2/",
          title: "Teams",
          inCall: true,
          micMuted: true,
          cameraOff: false,
          updatedAt: 1_700_000_000_001,
        },
      }),
    );
    expect(teams.type).toBe("meet.state");
    if (teams.type !== "meet.state" || teams.state === null) throw new Error("expected teams state");
    expect(teams.state.app).toBe("teams");
  });

  it("accepts native state for the new desktop call apps", () => {
    const parsed = parseMessage(
      JSON.stringify({
        v: PROTOCOL_VERSION,
        type: "native.state",
        state: {
          accessibilityTrusted: true,
          incoming: { app: "whatsapp", label: "WhatsApp" },
          active: {
            app: "telegram",
            micMuted: false,
            cameraOff: true,
            startedAt: 1_700_000_000_000,
            label: "Telegram",
          },
          updatedAt: 1_700_000_000_002,
        },
      }),
    );
    expect(parsed.type).toBe("native.state");
    if (parsed.type !== "native.state") return;
    expect(parsed.state.incoming?.app).toBe("whatsapp");
    expect(parsed.state.active?.app).toBe("telegram");
  });

  it("rejects unknown browser and native app names", () => {
    expect(() =>
      parseMessage(
        JSON.stringify({
          v: PROTOCOL_VERSION,
          type: "meet.state",
          state: {
            app: "discord",
            tabId: 1,
            url: "https://discord.com",
            title: "Discord",
            inCall: true,
            micMuted: false,
            cameraOff: false,
            updatedAt: 1,
          },
        }),
      ),
    ).toThrow(/meet.state payload is invalid/);

    expect(() =>
      parseMessage(
        JSON.stringify({
          v: PROTOCOL_VERSION,
          type: "native.state",
          state: {
            accessibilityTrusted: true,
            incoming: { app: "meet", label: "Meet" },
            active: null,
            updatedAt: 1,
          },
        }),
      ),
    ).toThrow(/native.state payload is invalid/);
  });

  it("keeps valid detected tabs and drops the rest", () => {
    const tab = { tabId: 3, app: "zoom", title: "Weekly sync", status: "lobby" };
    const message = parseMessage(JSON.stringify({ v: 1, type: "meet.state", state: null, tabs: [tab, { ...tab, status: "odd" }, 4] }));
    expect(message).toEqual({ v: 1, type: "meet.state", state: null, tabs: [tab] });
    expect(parseMessage(JSON.stringify({ v: 1, type: "command", command: "focusTab", tabId: 3 }))).toMatchObject({ tabId: 3 });
  });
});
