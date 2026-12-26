import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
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
            if (message.command === "toggleCamera") state.cameraOff = !state.cameraOff;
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
      preferredStartMuted: false,
      idle: false,
      call: {
        app: "zoom",
        tabId: 2,
        title: fixtures.calls.zoomWeb.title,
        micMuted: false,
        cameraOff: false,
        startedAt,
        inFront: false,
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
    const mic = request({ type: "popup.toggleMic", tabId: 2 });
    await vi.advanceTimersByTimeAsync(200);
    expect((await mic)?.state.call?.micMuted).toBe(true);

    const camera = request({ type: "popup.toggleCamera", tabId: 2 });
    await vi.advanceTimersByTimeAsync(200);
    expect((await camera)?.state.call?.cameraOff).toBe(true);

    const stale = await request({ type: "popup.toggleMic", tabId: 3 });
    expect(stale?.ok).toBe(false);
    expect(states.get(3).micMuted).toBe(false);

    const front = await request({ type: "popup.front", tabId: 2 });
    expect(chromeMock.tabs.update).toHaveBeenCalledWith(2, { active: true });
    expect(chromeMock.windows.update).toHaveBeenCalledWith(2, { focused: true });
    expect(front?.state.call?.inFront).toBe(true);
  });

  it("rejects popup actions from content scripts and other extensions", async () => {
    await authenticate();
    expect(
      await request(
        { type: "popup.toggleMic", tabId: 2 },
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

  it("returns to disconnected when authentication times out", async () => {
    socket().open();
    await vi.advanceTimersByTimeAsync(5000);
    const response = await request({ type: "popup.state" });
    expect(response?.state.connection).toBe("disconnected");
  });
});
