import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import {
  DEFAULT_SETTINGS,
  type CalendarEventRow,
  type NativeCallState,
  type NativeCommandName,
} from "@switchy/protocol";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import WebSocket from "ws";
import { SwitchyBridge } from "../src/bridge";
import { MemoryMicController } from "../src/mic/controller";
import { MemoryNativeWatcher } from "../src/native/watcher";

const NOW = 1_700_000_000_000;

const meeting: CalendarEventRow = {
  id: "1",
  title: "Design review",
  startMs: NOW + 8 * 60_000,
  endMs: NOW + 38 * 60_000,
  allDay: false,
  cancelled: false,
  declined: false,
  calendar: "Work",
  location: "",
  notes: "https://meet.google.com/abc-defg-hij",
  url: "",
  conferenceUrl: "",
};

function call(accessibilityTrusted: boolean): NativeCallState {
  return {
    accessibilityTrusted,
    incoming: null,
    active: accessibilityTrusted
      ? { app: "slack", micMuted: false, cameraOff: false, startedAt: NOW, label: "Slack huddle" }
      : null,
    updatedAt: NOW,
  };
}

/** The Mac app reads the calendar and watches calls with the permissions given to Switchy. */
describe("permissions held by the Mac app", () => {
  let bridge: SwitchyBridge;
  let sent: NativeCommandName[];
  let port: number;
  let sockets: WebSocket[];

  beforeEach(async () => {
    port = 19200 + Math.floor(Math.random() * 400);
    sent = [];
    sockets = [];
    const watcher = new MemoryNativeWatcher();
    watcher.setState(call(false));
    watcher.send = (command) => void sent.push(command);
    bridge = new SwitchyBridge({
      token: "test-token",
      port,
      settings: { ...DEFAULT_SETTINGS, sources: { ...DEFAULT_SETTINGS.sources } },
      mic: new MemoryMicController(),
      watcher,
      calendarDbPath: join(mkdtempSync(join(tmpdir(), "switchy-missing-")), "missing.db"),
      now: () => NOW,
    });
    await bridge.start();
  });

  afterEach(async () => {
    for (const socket of sockets) socket.close();
    await bridge.stop();
  });

  async function connect(role: "menubar" | "watcher") {
    const received: Array<{ type: string; command?: string }> = [];
    const socket = new WebSocket(`ws://127.0.0.1:${port}`);
    sockets.push(socket);
    socket.on("message", (data) => received.push(JSON.parse(String(data))));
    await new Promise((resolve) => socket.on("open", resolve));
    const send = (message: object) => socket.send(JSON.stringify({ v: 1, ...message }));
    send({ type: "hello", role, token: "test-token" });
    return { socket, received, send };
  }

  it("joins from the calendar the app read, without the calendar file", async () => {
    expect(bridge.getSnapshot().health.calendar).toBe(false);
    const app = await connect("menubar");
    app.send({ type: "calendar.state", state: { allowed: true, events: [meeting] } });
    await vi.waitFor(() => expect(bridge.getSnapshot().health.calendar).toBe(true));
    expect(bridge.getSnapshot().nextMeeting?.title).toBe("Design review");
    expect(bridge.getSnapshot().smartCall).toBe("join");

    app.send({ type: "calendar.state", state: { allowed: false, events: [] } });
    await vi.waitFor(() => expect(bridge.getSnapshot().health.calendar).toBe(false));
    expect(bridge.getSnapshot().nextMeeting).toBeNull();
  });

  it("presses through the app's watcher only, and goes back to its own when the app quits", async () => {
    const watcher = await connect("watcher");
    const menu = await connect("menubar");
    watcher.send({ type: "native.state", state: call(true) });
    await vi.waitFor(() => expect(bridge.getSnapshot().status).toBe("in-call"));
    expect(bridge.getSnapshot().health.accessibility).toBe(true);

    menu.send({ type: "command", command: "toggleMic" });
    await vi.waitFor(() =>
      expect(watcher.received).toContainEqual({ v: 1, type: "native.command", command: "toggleMic" }),
    );
    expect(sent).toEqual([]);

    watcher.socket.close();
    await vi.waitFor(() => expect(bridge.getSnapshot().status).toBe("idle"));
    expect(bridge.getSnapshot().health.accessibility).toBe(false);
  });

  it("keeps using its own watcher when only that one has permission", async () => {
    const watcher = await connect("watcher");
    const menu = await connect("menubar");
    bridge.applyNativeState(call(true));
    watcher.send({ type: "native.state", state: call(false) });
    menu.send({ type: "command", command: "leaveCall" });
    await vi.waitFor(() => expect(sent).toEqual(["leaveCall"]));
    expect(bridge.getSnapshot().health.accessibility).toBe(true);
    expect(watcher.received.some((message) => message.type === "native.command")).toBe(false);
  });
});
