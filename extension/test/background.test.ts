import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { DEFAULT_SETTINGS } from "@switchy/protocol";
import fixtures from "../../.design/handoff/updates/2026-12-25-01-browser-extension/fixtures.json";
import type { PopupRequest, PopupResponse } from "../src/popup-protocol";

type Listener = (...args: any[]) => any;

class ChromeEvent {
  listeners: Listener[] = [];
  addListener(listener: Listener) {
    this.listeners.push(listener);
  }
  emit(...args: any[]) {
    return this.listeners.map((listener) => listener(...args));
  }
}

const TOKEN = "test-only-secret-token";
const POPUP = "chrome-extension://switchy/popup.html";

class FakeSocket extends EventTarget {
  static CONNECTING = 0;
  static OPEN = 1;
  static CLOSING = 2;
  static CLOSED = 3;
  static instances: FakeSocket[] = [];
  readyState = 0;
  sent: any[] = [];
  constructor(readonly url: string) {
    super();
    FakeSocket.instances.push(this);
  }
  send(data: string) {
    this.sent.push(JSON.parse(data));
  }
  close() {
    if (this.readyState === 3) return;
    this.readyState = 3;
    this.dispatchEvent(new Event("close"));
  }
  open() {
    this.readyState = 1;
    this.dispatchEvent(new Event("open"));
  }
  receive(message: object) {
    this.dispatchEvent(new MessageEvent("message", { data: JSON.stringify({ v: 1, ...message }) }));
  }
}

describe("extension background popup messages", () => {
  let chromeMock: any;
  let online: boolean;
  let fetchMock: ReturnType<typeof vi.fn>;
  let tabs: any[];
  let states: Map<number, any>;
  let focusedWindow: number;

  const flush = async () => {
    for (let i = 0; i < 30; i++) await Promise.resolve();
  };
  const socket = () => FakeSocket.instances.at(-1)!;

  function request(message: PopupRequest, sender: object = { id: "switchy", url: POPUP }) {
    return new Promise<PopupResponse | undefined>((resolve) => {
      const listener = chromeMock.runtime.onMessage.listeners[0];
      const keep = listener(message, sender, resolve);
      if (!keep) resolve(undefined);
    });
  }

  function press(
    control: "call" | "mic" | "camera",
    kind: "join" | "start" | "answer" | "leave",
    tabId: number | null = null,
  ): PopupRequest {
    return { type: "popup.press", control, kind, tabId };
  }

  function snapshot(changes: object = {}) {
    socket().receive({
      type: "snapshot",
      snapshot: { status: "idle", source: "none", settings: DEFAULT_SETTINGS, nextMeeting: null, preview: false, ...changes },
    });
  }

  const commands = () => socket().sent.filter((message) => message.type === "command").map((message) => message.command);

  async function authenticate() {
    await flush();
    const ws = socket();
    ws.open();
    ws.receive({ type: "ack", ok: true });
    await flush();
    return ws;
  }

  function addCall(id: number, app: "meet" | "zoom" | "teams", inCall = true) {
    const urls = {
      meet: "https://meet.google.com/abc-defg-hij",
      zoom: "https://app.zoom.us/wc/123/join",
      teams: "https://teams.microsoft.com/v2/",
    };
    const title = {
      meet: fixtures.calls.meet.title,
      zoom: fixtures.calls.zoomWeb.title,
      teams: fixtures.calls.teamsWeb.title,
    }[app];
    const url = urls[app];
    tabs.push({ id, windowId: 2, active: false, url, title });
    states.set(id, { app, inCall, micMuted: false, cameraOff: false, title, url: urls[app] });
  }

  beforeEach(async () => {
    vi.resetModules();
    vi.useFakeTimers();
    FakeSocket.instances = [];
    online = true;
    focusedWindow = 1;
    tabs = [{ id: 1, windowId: 1, active: true, url: "https://docs.example.com/launch-notes" }];
    states = new Map();
    const stored: Record<string, unknown> = {};
    chromeMock = {
      action: {
        onClicked: new ChromeEvent(),
        setPopup: vi.fn(async () => undefined),
        openPopup: vi.fn(async () => undefined),
        setIcon: vi.fn(async () => undefined),
        setTitle: vi.fn(async () => undefined),
      },
      scripting: { executeScript: vi.fn(async () => [{ documentId: "doc-1", frameId: 0 }]) },
      alarms: { create: vi.fn(async () => undefined), onAlarm: new ChromeEvent() },
      storage: {
        session: {
          get: vi.fn(async (key: string) => ({ [key]: stored[key] })),
          set: vi.fn(async (values: object) => Object.assign(stored, values)),
        },
      },
      runtime: {
        id: "switchy",
        getURL: (path: string) => `chrome-extension://switchy/${path}`,
        onInstalled: new ChromeEvent(),
        onStartup: new ChromeEvent(),
        onMessage: new ChromeEvent(),
      },
      tabs: {
        query: vi.fn(async () => tabs.filter((tab) => states.has(tab.id))),
        get: vi.fn(async (id: number) => {
          const tab = tabs.find((item) => item.id === id);
          if (!tab) throw new Error("No tab");
          return { ...tab };
        }),
        update: vi.fn(async (id: number, changes: object) => {
          const tab = tabs.find((item) => item.id === id);
          Object.assign(tab, changes);
          return { ...tab };
        }),
        sendMessage: vi.fn(async (id: number, message: any) => {
          const state = states.get(id);
          if (!state) throw new Error("No content script");
          if (message.type === "meet.query") return { ...state };
          if (message.type === "meet.command") {
            if (message.command === "toggleMic") state.micMuted = !state.micMuted;
            if (message.command === "leaveCall") state.inCall = false;
            if (message.command === "toggleCamera") state.cameraOff = !state.cameraOff;
            if (message.command === "join") {
              state.lobby = false;
              state.inCall = true;
            }
            return { ok: true };
          }
          return null;
        }),
        onRemoved: new ChromeEvent(),
        onUpdated: new ChromeEvent(),
      },
      windows: {
        getLastFocused: vi.fn(async () => ({ id: focusedWindow, state: "normal" })),
        get: vi.fn(async (id: number) => ({ id, state: "normal" })),
        update: vi.fn(async (id: number) => {
          focusedWindow = id;
        }),
      },
    };
    fetchMock = vi.fn(async () => {
      if (!online) throw new Error("offline");
      return { ok: true, status: 200, json: async () => ({ token: TOKEN, port: 17891 }) };
    });
    vi.stubGlobal("chrome", chromeMock);
    vi.stubGlobal("fetch", fetchMock);
    vi.stubGlobal("WebSocket", FakeSocket);
    addCall(2, "zoom");
    addCall(3, "meet", false);
    await import("../src/background");
    await flush();
  });

  afterEach(() => {
    vi.clearAllTimers();
    vi.useRealTimers();
    vi.unstubAllGlobals();
  });

  it("reports connected only after authentication and never returns the token", async () => {
    socket().open();
    let response = await request({ type: "popup.state" });
    expect(response?.state.connection).toBe("connecting");
    expect(chromeMock.action.setTitle).toHaveBeenLastCalledWith({ title: "Switchy, disconnected" });

    socket().receive({ type: "ack", ok: true });
    await flush();
    const startedAt = Date.now() - fixtures.calls.zoomWeb.seconds * 1000;
    socket().receive({
      type: "snapshot",
      snapshot: {
        status: "in-call",
        source: "zoom",
        callLocation: "web",
        callTitle: fixtures.calls.zoomWeb.title,
        startedAt,
        preview: false,
      },
    });
    response = await request({ type: "popup.state" });
    expect(response?.state).toEqual({
      connection: "connected",
      port: 17891,
      tokenRejected: false,
      call: {
        app: "zoom",
        tabId: 2,
        title: fixtures.calls.zoomWeb.title,
        label: "Zoom Web",
        startedAt,
        inFront: false,
        incoming: false,
      },
      tiles: {
        call: { kind: "leave", app: "zoom", detail: "meeting" },
        mic: { cut: false, detail: "On" },
        camera: { cut: false, available: true, detail: "On" },
      },
    });
    expect(JSON.stringify(response)).not.toContain(TOKEN);
    expect(JSON.stringify(await chromeMock.storage.session.set.mock.calls)).not.toContain(TOKEN);
    expect(chromeMock.action.setIcon).toHaveBeenLastCalledWith({
      path: { 16: "/icons/in-call-16.png", 24: "/icons/in-call-24.png", 32: "/icons/in-call-32.png" },
    });

    states.get(2).inCall = false;
    response = await request({ type: "popup.state" });
    expect(response?.state.call).toBeNull();
    expect(chromeMock.action.setTitle).toHaveBeenLastCalledWith({ title: "Switchy, connected" });
  });

  it("controls the displayed background tab and brings its window to front", async () => {
    await authenticate();
    const mic = request(press("mic", "leave", 2));
    await vi.advanceTimersByTimeAsync(200);
    expect((await mic)?.state.tiles?.mic.cut).toBe(true);

    const camera = request(press("camera", "leave", 2));
    await vi.advanceTimersByTimeAsync(200);
    expect((await camera)?.state.tiles?.camera.cut).toBe(true);

    const stale = await request(press("mic", "leave", 3));
    expect(stale?.ok).toBe(false);
    expect(states.get(3).micMuted).toBe(false);

    const front = await request({ type: "popup.front", tabId: 2 });
    expect(chromeMock.tabs.update).toHaveBeenCalledWith(2, { active: true });
    expect(chromeMock.windows.update).toHaveBeenCalledWith(2, { focused: true });
    expect(front?.state.call?.inFront).toBe(true);
  });

  it("leaves the call from its tab and goes back to the idle tiles", async () => {
    await authenticate();
    snapshot();
    const leave = request(press("call", "leave", 2));
    await vi.advanceTimersByTimeAsync(200);
    const state = (await leave)?.state;
    expect(state?.call).toBeNull();
    expect(state?.tiles?.call).toEqual({ kind: "start", app: "meet", detail: "Google Meet" });
    expect(commands()).toEqual([]);
  });

  it("sends idle tile presses to the Mac app and waits for its answer", async () => {
    states.get(2).inCall = false;
    await authenticate();
    snapshot({ nextMeeting: { title: "Design review", startMs: Date.now() + 5 * 60_000 } });
    const tiles = (await request({ type: "popup.state" }))?.state.tiles;
    expect(tiles).toEqual({
      call: { kind: "join", app: "meet", detail: "in 5 min", hint: "Design review" },
      mic: { cut: false, detail: "Starts unmuted" },
      camera: { cut: false, available: true, detail: "Starts on" },
    });

    for (const [control, command] of [["call", "joinMeeting"], ["mic", "toggleMic"], ["camera", "toggleCamera"]] as const) {
      const pressed = request(press(control, "join"));
      await flush();
      expect(commands().at(-1)).toBe(command);
      if (control === "mic") snapshot({ settings: { ...DEFAULT_SETTINGS, preferredStartMuted: true }, nextMeeting: { title: "Design review", startMs: Date.now() } });
      socket().receive({ type: "ack", ok: true });
      const response = await pressed;
      expect(response?.ok).toBe(true);
      if (control === "mic") expect(response?.state.tiles?.mic).toEqual({ cut: true, detail: "Starts muted" });
    }

    const unanswered = request(press("mic", "join"));
    await vi.advanceTimersByTimeAsync(2000);
    expect((await unanswered)?.error).toBe("Switchy did not respond.");
  });

  it("drops a press when a call has started since the tiles were drawn", async () => {
    states.get(2).inCall = false;
    await authenticate();
    snapshot({ status: "in-call", source: "slack", callLocation: "desktop", callTitle: "Huddle", startedAt: 1, micMuted: true });
    expect((await request(press("mic", "start")))?.ok).toBe(false);
    expect((await request(press("call", "start")))?.ok).toBe(false);
    expect(commands()).toEqual([]);
  });

  it("controls a desktop call and answers a ringing one", async () => {
    states.get(2).inCall = false;
    await authenticate();
    snapshot({
      status: "in-call", source: "slack", callLocation: "desktop", callTitle: "Priya", startedAt: 1,
      micMuted: true, cameraOff: true, cameraAvailable: true,
    });
    let state = (await request({ type: "popup.state" }))?.state;
    expect(state?.call).toMatchObject({ app: "slack", title: "Priya", tabId: null });
    expect(state?.tiles).toEqual({
      call: { kind: "leave", app: "slack", detail: "huddle" },
      mic: { cut: true, detail: "Muted" },
      camera: { cut: true, available: true, detail: "Off" },
    });

    snapshot({
      status: "incoming", source: "facetime", via: "iphone", callLocation: "desktop", callTitle: "Mum",
      incoming: { app: "facetime", label: "iPhone Call", via: "iphone" },
    });
    state = (await request({ type: "popup.state" }))?.state;
    expect(state?.tiles?.call).toEqual({ kind: "answer", app: "facetime", detail: "iPhone call" });
    expect(state?.tiles?.camera.available).toBe(false);
    const answer = request(press("call", "answer"));
    await flush();
    expect(commands()).toEqual(["answerCall"]);
    socket().receive({ type: "ack", ok: true });
    expect((await answer)?.ok).toBe(true);
  });

  it("rejects popup actions from content scripts and other extensions", async () => {
    await authenticate();
    expect(
      await request(
        press("mic", "leave", 2),
        { id: "switchy", url: "https://meet.google.com/abc-defg-hij", tab: { id: 3 } },
      ),
    ).toBeUndefined();
    expect(await request({ type: "popup.state" }, { id: "other", url: POPUP })).toBeUndefined();
    expect(states.get(2).micMuted).toBe(false);
  });

  it("accepts popup actions only from the page the panel was opened in", async () => {
    await authenticate();
    const sender = { id: "switchy", url: "https://docs.example.com/", documentId: "doc-1", tab: { id: 1 } };
    expect(await request({ type: "popup.state" }, sender)).toBeUndefined();

    chromeMock.action.onClicked.emit(tabs[0]);
    expect((await request({ type: "popup.state" }, sender))?.state.connection).toBe("connected");
    expect(await request({ type: "popup.state" }, { ...sender, documentId: "doc-2" })).toBeUndefined();
    expect(chromeMock.action.openPopup).not.toHaveBeenCalled();
  });

  it("falls back to the browser popup where the panel cannot be injected", async () => {
    chromeMock.scripting.executeScript.mockRejectedValueOnce(new Error("Cannot access chrome:// URL"));
    chromeMock.action.onClicked.emit({ id: 1, url: "chrome://extensions" });
    await flush();
    expect(chromeMock.action.openPopup).toHaveBeenCalledOnce();
    expect(chromeMock.action.setPopup).toHaveBeenLastCalledWith({ popup: "" });
  });

  it("reconnects immediately, reports failures, and detects a rejected token", async () => {
    await authenticate();
    online = false;
    socket().close();
    await flush();
    let response = await request({ type: "popup.reconnect" });
    expect(response?.ok).toBe(false);
    expect(response?.state.connection).toBe("disconnected");
    expect(response?.state.port).toBe(17891);

    online = true;
    const reconnecting = request({ type: "popup.reconnect" });
    await flush();
    socket().open();
    socket().receive({ type: "error", error: "invalid token" });
    response = await reconnecting;
    expect(response?.state.connection).toBe("disconnected");
    expect(response?.state.tokenRejected).toBe(true);

    const retry = request({ type: "popup.reconnect" });
    await authenticate();
    expect((await retry)?.state.connection).toBe("connected");

    const previous = socket();
    const again = request({ type: "popup.reconnect" });
    await flush();
    expect(previous.readyState).toBe(3);
    expect(socket()).not.toBe(previous);
    await authenticate();
    expect((await again)?.state.connection).toBe("connected");
  });

  it("controls mic, camera, and join from a Meet lobby without treating it as a call", async () => {
    states.get(2).inCall = false;
    states.get(3).lobby = true;
    states.get(3).micMuted = true;
    states.get(3).cameraOff = true;
    await authenticate();
    snapshot();

    const state = (await request({ type: "popup.state" }))?.state;
    expect(state?.call).toMatchObject({ app: "meet", tabId: 3, lobby: true, startedAt: null, incoming: false });
    expect(state?.tiles).toEqual({
      call: { kind: "join", app: "meet", detail: "meeting" },
      mic: { cut: true, detail: "Muted" },
      camera: { cut: true, available: true, detail: "Off" },
    });
    expect(chromeMock.action.setTitle).toHaveBeenLastCalledWith({ title: "Switchy, connected" });
    expect(socket().sent.filter((message) => message.type === "meet.state").at(-1).state).toMatchObject({
      tabId: 3,
      inCall: false,
      lobby: true,
      micMuted: true,
      cameraOff: true,
    });

    const mic = request(press("mic", "join", 3));
    await vi.advanceTimersByTimeAsync(200);
    expect((await mic)?.state.tiles?.mic.cut).toBe(false);
    expect(states.get(3).micMuted).toBe(false);
    expect(commands()).toEqual([]);

    const camera = request(press("camera", "join", 3));
    await vi.advanceTimersByTimeAsync(200);
    expect((await camera)?.state.tiles?.camera.cut).toBe(false);
    expect(states.get(3).cameraOff).toBe(false);

    const join = request(press("call", "join", 3));
    await vi.advanceTimersByTimeAsync(200);
    expect(chromeMock.tabs.sendMessage).toHaveBeenCalledWith(3, { type: "meet.command", command: "join" });
    expect((await join)?.state.call).toMatchObject({ tabId: 3 });
    expect((await join)?.state.call?.lobby).toBeUndefined();
    expect((await join)?.state.tiles?.call.kind).toBe("leave");
    expect(states.get(3).inCall).toBe(true);
  });

  it("reports every call tab with its status, also one it cannot read", async () => {
    states.get(3).lobby = true;
    tabs.push({ id: 4, windowId: 2, active: false, url: "https://teams.microsoft.com/v2/", title: "Chat | Microsoft Teams" });
    states.set(4, null);
    await authenticate();
    expect(socket().sent.filter((message) => message.type === "meet.state").at(-1).tabs).toEqual([
      { tabId: 2, app: "zoom", title: fixtures.calls.zoomWeb.title, status: "in-call" },
      { tabId: 3, app: "meet", title: fixtures.calls.meet.title, status: "lobby" },
      { tabId: 4, app: "teams", title: "Chat | Microsoft Teams", status: "idle" },
    ]);
  });

  it("brings a call tab to front for the Mac app, and no other tab", async () => {
    await authenticate();
    socket().receive({ type: "meet.command", command: "focusTab", app: "meet", tabId: 3 });
    await flush();
    expect(chromeMock.tabs.update).toHaveBeenCalledWith(3, { active: true });
    expect(chromeMock.windows.update).toHaveBeenCalledWith(2, { focused: true });
    socket().receive({ type: "meet.command", command: "focusTab", app: "meet", tabId: 1 });
    socket().receive({ type: "meet.command", command: "focusTab", app: "meet", tabId: 99 });
    await flush();
    expect(chromeMock.tabs.update).toHaveBeenCalledOnce();
  });

  it("returns to disconnected when authentication times out", async () => {
    socket().open();
    await vi.advanceTimersByTimeAsync(5000);
    const response = await request({ type: "popup.state" });
    expect(response?.state.connection).toBe("disconnected");
  });
});
