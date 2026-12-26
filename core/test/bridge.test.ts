import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { DEFAULT_SETTINGS, encodeMessage, helloMessage, meetStateMessage, parseMessage } from "@calldeck/protocol";
import { afterEach, describe, expect, it } from "vitest";
import WebSocket from "ws";
import { CallDeckBridge } from "../src/bridge";
import { MemoryMicController } from "../src/mic/controller";
import { MemoryNativeWatcher } from "../src/native/watcher";

async function waitFor(predicate: () => boolean, timeoutMs = 2000): Promise<void> {
  const start = Date.now();
  while (!predicate()) {
    if (Date.now() - start > timeoutMs) throw new Error("timeout");
    await new Promise((resolve) => setTimeout(resolve, 20));
  }
}

describe("local bridge integration", () => {
  let bridge: CallDeckBridge | undefined;

  afterEach(async () => {
    await bridge?.stop();
    bridge = undefined;
  });

  it("aggregates Meet state and falls back when the extension disconnects", async () => {
    const port = 18000 + Math.floor(Math.random() * 1000);
    const mic = new MemoryMicController({ muted: false, method: "mute", available: true });
    const watcher = new MemoryNativeWatcher();
    bridge = new CallDeckBridge({
      token: "test-token",
      port,
      settings: { ...DEFAULT_SETTINGS, sources: { ...DEFAULT_SETTINGS.sources } },
      mic,
      watcher,
      calendarDbPath: join(mkdtempSync(join(tmpdir(), "calldeck-missing-")), "missing.db"),
    });
    await bridge.start();

    const socket = new WebSocket(`ws://127.0.0.1:${port}`);
    await new Promise<void>((resolve, reject) => {
      socket.once("open", () => resolve());
      socket.once("error", reject);
    });
    socket.send(encodeMessage(helloMessage("extension", "test-token")));
    socket.send(
      encodeMessage(
        meetStateMessage({
          tabId: 7,
          url: "https://meet.google.com/abc-defg-hij",
          title: "Standup",
          inCall: true,
          micMuted: true,
          cameraOff: false,
          updatedAt: Date.now(),
        }),
      ),
    );

    await waitFor(() => bridge?.getSnapshot().source === "meet");
    expect(bridge.getSnapshot().keys.mic).toBe("muted");
    expect(bridge.getSnapshot().keys.smartCall).toBe("leave");

    socket.close();
    await waitFor(() => bridge?.getSnapshot().health.extension === false);
    expect(bridge.getSnapshot().status).toBe("idle");
    expect(bridge.getSnapshot().keys.smartCall).toBe("join");
  });

  it("rejects a websocket hello with the wrong token", async () => {
    const port = 19000 + Math.floor(Math.random() * 1000);
    bridge = new CallDeckBridge({
      token: "test-token",
      port,
      settings: { ...DEFAULT_SETTINGS, sources: { ...DEFAULT_SETTINGS.sources } },
      mic: new MemoryMicController(),
      watcher: new MemoryNativeWatcher(),
    });
    await bridge.start();

    const socket = new WebSocket(`ws://127.0.0.1:${port}`);
    const messages: string[] = [];
    socket.on("message", (data) => messages.push(String(data)));
    await new Promise<void>((resolve, reject) => {
      socket.once("open", () => resolve());
      socket.once("error", reject);
    });
    socket.send(encodeMessage(helloMessage("plugin", "wrong-token")));
    await waitFor(() => messages.length > 0);
    const parsed = parseMessage(messages[0] ?? "");
    expect(parsed.type).toBe("error");
    socket.close();
  });
});
