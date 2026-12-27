import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import {
  DEFAULT_SETTINGS,
  commandMessage,
  encodeMessage,
  helloMessage,
  meetStateMessage,
  parseMessage,
  type ProtocolMessage,
} from "@switchy/protocol";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import WebSocket from "ws";
import { SwitchyBridge } from "../src/bridge";
import { MemoryMicController } from "../src/mic/controller";
import { MemoryNativeWatcher } from "../src/native/watcher";

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

async function waitFor(predicate: () => boolean, timeoutMs = 3000): Promise<void> {
  const start = Date.now();
  while (!predicate()) {
    if (Date.now() - start > timeoutMs) throw new Error("timeout");
    await sleep(20);
  }
}

describe("starting mute state", () => {
  let bridge: SwitchyBridge | undefined;
  let mic: MemoryMicController;
  let extension: WebSocket | undefined;
  let received: ProtocolMessage[] = [];
  const originalHome = process.env.HOME;

  beforeEach(() => {
    process.env.HOME = mkdtempSync(join(tmpdir(), "switchy-home-"));
  });

  afterEach(async () => {
    extension?.close();
    extension = undefined;
    await bridge?.stop();
    bridge = undefined;
    process.env.HOME = originalHome;
  });

  async function start(preferredStartMuted: boolean): Promise<number> {
    const port = 20000 + Math.floor(Math.random() * 1000);
    mic = new MemoryMicController({ muted: false, method: "mute", available: true });
    bridge = new SwitchyBridge({
      token: "test-token",
      port,
      settings: {
        ...DEFAULT_SETTINGS,
        sources: { ...DEFAULT_SETTINGS.sources },
        preferredStartMuted,
      },
      mic,
      watcher: new MemoryNativeWatcher(),
      calendarDbPath: join(mkdtempSync(join(tmpdir(), "switchy-missing-")), "missing.db"),
    });
    await bridge.start();
    received = [];
    extension = new WebSocket("ws://127.0.0.1:" + port);
    await new Promise<void>((resolve, reject) => {
      extension!.once("open", () => resolve());
      extension!.once("error", reject);
    });
    extension.on("message", (data) => received.push(parseMessage(String(data))));
    extension.send(encodeMessage(helloMessage("extension", "test-token")));
    await sleep(50);
    return port;
  }

  function meet(inCall: boolean, micMuted: boolean): void {
    extension!.send(
      encodeMessage(
        meetStateMessage({
          tabId: 7,
          url: "https://meet.google.com/abc-defg-hij",
          title: "Standup",
          inCall,
          micMuted,
          cameraOff: false,
          updatedAt: Date.now(),
        }),
      ),
    );
  }

  function micToggles(): number {
    return received.filter((m) => m.type === "meet.command" && m.command === "toggleMic").length;
  }

  function startMutes(): number {
    return received.filter((m) => m.type === "meet.command" && m.command === "muteMic").length;
  }

  it("idle mute toggles preferredStartMuted without touching system audio", async () => {
    await start(false);
    expect(bridge!.getSnapshot().micMode).toBe("start");
    expect(bridge!.getSnapshot().keys.mic).toBe("unmuted");
    extension!.send(encodeMessage(commandMessage("toggleMic")));
    await waitFor(() => bridge!.getSnapshot().settings.preferredStartMuted === true);
    expect(bridge!.getSnapshot().keys.mic).toBe("muted");
    expect((await mic.read()).muted).toBe(false);
    extension!.send(encodeMessage(commandMessage("toggleMic")));
    await waitFor(() => bridge!.getSnapshot().settings.preferredStartMuted === false);
    expect((await mic.read()).muted).toBe(false);
  });

  it("mutes a call that starts unmuted when start muted is chosen", async () => {
    await start(true);
    meet(true, false);
    await waitFor(() => bridge!.getSnapshot().status === "in-call");
    await sleep(SwitchyBridge.START_MUTE_SETTLE_MS + 400);
    expect(startMutes()).toBe(1);
    expect(micToggles()).toBe(0);
  });

  it("never unmutes a call that starts muted when start unmuted is chosen", async () => {
    await start(false);
    meet(true, true);
    await waitFor(() => bridge!.getSnapshot().status === "in-call");
    await sleep(SwitchyBridge.START_MUTE_SETTLE_MS + 400);
    expect(startMutes()).toBe(0);
    expect(micToggles()).toBe(0);
  });

  it("does not toggle when the call already matches the starting mute state", async () => {
    await start(true);
    meet(true, true);
    await waitFor(() => bridge!.getSnapshot().status === "in-call");
    meet(true, true);
    await sleep(SwitchyBridge.START_MUTE_SETTLE_MS + 1500);
    expect(startMutes()).toBe(0);
  });

  it("in a call, mute toggles only the call and keeps the starting preference", async () => {
    await start(true);
    meet(true, true);
    await waitFor(() => bridge!.getSnapshot().status === "in-call");
    await sleep(SwitchyBridge.START_MUTE_SETTLE_MS + 300);
    extension!.send(encodeMessage(commandMessage("toggleMic")));
    await sleep(200);
    expect(micToggles()).toBe(1);
    expect(bridge!.getSnapshot().settings.preferredStartMuted).toBe(true);
    expect((await mic.read()).muted).toBe(false);
    meet(false, false);
    await waitFor(() => bridge!.getSnapshot().status === "idle");
    expect(bridge!.getSnapshot().keys.mic).toBe("muted");
  });

  it("ignores the Google Meet lobby and starts the timer and start mute only after joining", async () => {
    await start(true);
    // The extension reports the pre-join lobby / waiting room as not in a call.
    extension!.send(
      encodeMessage(
        meetStateMessage(
          {
            tabId: 7,
            url: "https://meet.google.com/abc-defg-hij",
            title: "Standup",
            inCall: false,
            lobby: true,
            micMuted: false,
            cameraOff: false,
            updatedAt: Date.now(),
          },
          [{ tabId: 7, app: "meet", title: "Standup", status: "lobby" }],
        ),
      ),
    );
    await sleep(300);
    expect(bridge!.getSnapshot().status).toBe("idle");
    expect(bridge!.getSnapshot().startedAt).toBeNull();
    expect(bridge!.getSnapshot().micMode).toBe("call");
    await sleep(SwitchyBridge.START_MUTE_SETTLE_MS + 300);
    expect(startMutes()).toBe(0);

    const joinedAt = Date.now();
    meet(true, false);
    await waitFor(() => bridge!.getSnapshot().status === "in-call");
    const startedAt = bridge!.getSnapshot().startedAt ?? 0;
    expect(startedAt).toBeGreaterThanOrEqual(joinedAt - 50);
    expect(Date.now() - startedAt).toBeLessThan(1500);
    await sleep(SwitchyBridge.START_MUTE_SETTLE_MS + 400);
    expect(startMutes()).toBe(1);
  });

  it("does not mute again when the extension reconnects during the call", async () => {
    const port = await start(true);
    meet(true, false);
    await sleep(SwitchyBridge.START_MUTE_SETTLE_MS + 300);
    expect(startMutes()).toBe(1);

    extension!.close();
    await waitFor(() => bridge!.getSnapshot().health.extension === false);
    extension = new WebSocket("ws://127.0.0.1:" + port);
    await new Promise<void>((resolve) => extension!.once("open", () => resolve()));
    extension.on("message", (data) => received.push(parseMessage(String(data))));
    extension.send(encodeMessage(helloMessage("extension", "test-token")));
    meet(true, false);
    await sleep(SwitchyBridge.START_MUTE_SETTLE_MS + 300);
    expect(startMutes()).toBe(1);
  });
});
