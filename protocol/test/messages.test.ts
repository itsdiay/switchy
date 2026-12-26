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
});
