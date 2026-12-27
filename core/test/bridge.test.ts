import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { DEFAULT_SETTINGS, commandMessage, encodeMessage, helloMessage, meetStateMessage, parseMessage } from "@switchy/protocol";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import WebSocket from "ws";
import { SwitchyBridge } from "../src/bridge";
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
  let bridge: SwitchyBridge | undefined;

  const realHome = process.env.HOME;

  // Camera presses save settings, so keep them away from the real ones.
  beforeEach(() => {
    process.env.HOME = mkdtempSync(join(tmpdir(), "switchy-home-"));
  });

  afterEach(async () => {
    await bridge?.stop();
    bridge = undefined;
    process.env.HOME = realHome;
  });

  it("aggregates Meet state and falls back when the extension disconnects", async () => {
    const port = 18000 + Math.floor(Math.random() * 1000);
    const mic = new MemoryMicController({ muted: false, method: "mute", available: true });
    const watcher = new MemoryNativeWatcher();
    bridge = new SwitchyBridge({
      token: "test-token",
      port,
      settings: { ...DEFAULT_SETTINGS, sources: { ...DEFAULT_SETTINGS.sources } },
      mic,
      watcher,
      calendarDbPath: join(mkdtempSync(join(tmpdir(), "switchy-missing-")), "missing.db"),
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
    expect(bridge.getSnapshot().keys.smartCall).toBe("start");
  });

  async function cameraHarness(cameraOff: boolean) {
    const port = 20000 + Math.floor(Math.random() * 1000);
    bridge = new SwitchyBridge({
      token: "test-token",
      port,
      settings: { ...DEFAULT_SETTINGS, preferredStartCameraOff: cameraOff },
      mic: new MemoryMicController(),
      watcher: new MemoryNativeWatcher(),
      cameraStartDelayMs: 40,
    });
    await bridge.start();
    const commands: string[] = [];
    const connect = async (role: "extension" | "plugin") => {
      const socket = new WebSocket(`ws://127.0.0.1:${port}`);
      socket.on("message", (data) => {
        const message = parseMessage(String(data));
        if (message.type === "meet.command") commands.push(message.command);
      });
      await new Promise<void>((resolve, reject) => {
        socket.once("open", () => resolve());
        socket.once("error", reject);
      });
      socket.send(encodeMessage(helloMessage(role, "test-token")));
      return socket;
    };
    const call = (inCall: boolean) =>
      encodeMessage(
        meetStateMessage({
          tabId: 7,
          url: "https://meet.google.com/abc-defg-hij",
          title: "Standup",
          inCall,
          micMuted: false,
          cameraOff: false,
          updatedAt: Date.now(),
        }),
      );
    return { commands, connect, call };
  }

  const settle = () => new Promise((resolve) => setTimeout(resolve, 150));

  it("turns the camera off once when a call starts, and not again after a reconnect", async () => {
    const { commands, connect, call } = await cameraHarness(true);
    const first = await connect("extension");
    first.send(call(true));
    await settle();
    expect(commands).toEqual(["turnCameraOff"]);

    first.close();
    await waitFor(() => bridge?.getSnapshot().health.extension === false);
    const second = await connect("extension");
    second.send(call(true));
    await settle();
    expect(commands).toEqual(["turnCameraOff"]);

    second.send(call(false));
    await settle();
    second.send(call(true));
    await settle();
    expect(commands).toEqual(["turnCameraOff", "turnCameraOff"]);
  });

  it("never touches the camera when the key is set to on", async () => {
    const { commands, connect, call } = await cameraHarness(false);
    (await connect("extension")).send(call(true));
    await settle();
    expect(commands).toEqual([]);
  });

  it("uses the camera key to choose the next call's start, then to toggle the call", async () => {
    const { commands, connect, call } = await cameraHarness(false);
    const plugin = await connect("plugin");
    plugin.send(encodeMessage(commandMessage("toggleCamera")));
    await waitFor(() => bridge?.getSnapshot().keys.camera === "off");
    plugin.send(encodeMessage(commandMessage("toggleCamera")));
    await waitFor(() => bridge?.getSnapshot().keys.camera === "on");

    (await connect("extension")).send(call(true));
    await waitFor(() => bridge?.getSnapshot().status === "in-call");
    plugin.send(encodeMessage(commandMessage("toggleCamera")));
    await waitFor(() => commands.length > 0);
    expect(commands).toEqual(["toggleCamera"]);
    expect(bridge?.getSnapshot().settings.preferredStartCameraOff).toBe(false);
  });

  it("routes lobby mic, camera, and join without starting a call", async () => {
    const { commands, connect } = await cameraHarness(false);
    const extension = await connect("extension");
    const plugin = await connect("plugin");
    extension.send(
      encodeMessage(
        meetStateMessage(
          {
            tabId: 7,
            url: "https://meet.google.com/abc-defg-hij",
            title: "Standup",
            inCall: false,
            lobby: true,
            micMuted: true,
            cameraOff: true,
            updatedAt: Date.now(),
          },
          [{ tabId: 7, app: "meet", title: "Standup", status: "lobby" }],
        ),
      ),
    );
    await waitFor(() => bridge?.getSnapshot().micMode === "call");
    expect(bridge?.getSnapshot().status).toBe("idle");
    expect(bridge?.getSnapshot().startedAt).toBeNull();
    expect(bridge?.getSnapshot().keys.mic).toBe("muted");
    expect(bridge?.getSnapshot().keys.camera).toBe("off");
    expect(bridge?.getSnapshot().keys.smartCall).toBe("join");
    expect(bridge?.getSnapshot().settings.preferredStartMuted).toBe(false);

    plugin.send(encodeMessage(commandMessage("toggleMic")));
    plugin.send(encodeMessage(commandMessage("toggleCamera")));
    plugin.send(encodeMessage(commandMessage("smartCall")));
    await waitFor(() => commands.length >= 3);
    expect(commands).toEqual(["toggleMic", "toggleCamera", "join"]);
    expect(bridge?.getSnapshot().status).toBe("idle");
    expect(bridge?.getSnapshot().settings.preferredStartMuted).toBe(false);
    expect(bridge?.getSnapshot().settings.preferredStartCameraOff).toBe(false);
  });

  it("lists the extension's call tabs, brings one to front, and forgets them when it leaves", async () => {
    const { connect } = await cameraHarness(false);
    const extension = await connect("extension");
    const received: unknown[] = [];
    extension.on("message", (data) => {
      const message = parseMessage(String(data));
      if (message.type === "meet.command") received.push(message);
    });
    extension.send(encodeMessage(meetStateMessage(null, [{ tabId: 7, app: "meet", title: "Meet - Standup", status: "lobby" }])));
    await waitFor(() => bridge?.getSnapshot().detected.tabs.length === 1);
    expect(bridge?.getSnapshot().detected.tabs[0]).toEqual({ tabId: 7, app: "meet", title: "Standup", status: "lobby" });

    const app = await connect("plugin");
    app.send(encodeMessage(commandMessage("focusTab", { tabId: 8 })));
    app.send(encodeMessage(commandMessage("focusTab", { tabId: 7 })));
    await waitFor(() => received.length > 0);
    await settle();
    expect(received).toEqual([{ v: 1, type: "meet.command", command: "focusTab", app: "meet", tabId: 7 }]);

    extension.close();
    await waitFor(() => bridge?.getSnapshot().detected.tabs.length === 0);
  });

  it("rejects a websocket hello with the wrong token", async () => {
    const port = 19000 + Math.floor(Math.random() * 1000);
    bridge = new SwitchyBridge({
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
