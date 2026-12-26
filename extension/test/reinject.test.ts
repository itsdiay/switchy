import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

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

const CALLS = {
  meet: {
    id: 2,
    url: "https://meet.google.com/abc-defg-hij",
    title: "Standup",
    state: {
      app: "meet",
      inCall: true,
      micMuted: false,
      cameraOff: false,
      title: "Standup",
      url: "https://meet.google.com/abc-defg-hij",
    },
  },
  zoom: {
    id: 3,
    url: "https://app.zoom.us/wc/123/join",
    title: "Design review",
    state: {
      app: "zoom",
      inCall: true,
      micMuted: true,
      cameraOff: false,
      title: "Design review",
      url: "https://app.zoom.us/wc/123/join",
    },
  },
  teams: {
    id: 4,
    url: "https://teams.microsoft.com/v2/",
    title: "Weekly sync",
    state: {
      app: "teams",
      inCall: false,
      micMuted: false,
      cameraOff: true,
      title: "Weekly sync",
      url: "https://teams.microsoft.com/v2/",
    },
  },
} as const;

describe("content script reinjection from the background worker", () => {
  let chromeMock: any;
  let tabs: any[];
  let liveScripts: Set<number>;
  let injectFailures: Set<number>;

  const flush = async () => {
    for (let i = 0; i < 40; i++) await Promise.resolve();
  };

  function addTab(call: (typeof CALLS)[keyof typeof CALLS], extras: object = {}) {
    tabs.push({
      id: call.id,
      windowId: 1,
      active: false,
      url: call.url,
      title: call.title,
      status: "complete",
      discarded: false,
      ...extras,
    });
  }

  beforeEach(async () => {
    vi.resetModules();
    vi.useFakeTimers();
    liveScripts = new Set();
    injectFailures = new Set();
    tabs = [{ id: 1, windowId: 1, active: true, url: "https://docs.example.com/", title: "Notes" }];
    addTab(CALLS.meet);
    addTab(CALLS.zoom);
    addTab(CALLS.teams);

    chromeMock = {
      action: {
        onClicked: new ChromeEvent(),
        setPopup: vi.fn(async () => undefined),
        openPopup: vi.fn(async () => undefined),
        setIcon: vi.fn(async () => undefined),
        setTitle: vi.fn(async () => undefined),
      },
      scripting: {
        executeScript: vi.fn(async ({ target, files }: { target: { tabId: number }; files: string[] }) => {
          if (files[0] !== "dist/content.js") return [{ documentId: "panel" }];
          if (injectFailures.has(target.tabId)) throw new Error("Cannot access tab");
          liveScripts.add(target.tabId);
          return [{ documentId: `doc-${target.tabId}` }];
        }),
      },
      alarms: { create: vi.fn(async () => undefined), onAlarm: new ChromeEvent() },
      storage: {
        session: {
          get: vi.fn(async () => ({})),
          set: vi.fn(async () => undefined),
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
        query: vi.fn(async () => tabs.map((tab) => ({ ...tab }))),
        get: vi.fn(async (id: number) => {
          const tab = tabs.find((item) => item.id === id);
          if (!tab) throw new Error("No tab");
          return { ...tab };
        }),
        sendMessage: vi.fn(async (id: number, message: { type?: string }) => {
          if (!liveScripts.has(id)) throw new Error("Could not establish connection. Receiving end does not exist.");
          const call = Object.values(CALLS).find((item) => item.id === id);
          if (message.type === "meet.query") return call ? { ...call.state } : null;
          return { ok: true };
        }),
        onRemoved: new ChromeEvent(),
        onUpdated: new ChromeEvent(),
      },
      windows: {
        getLastFocused: vi.fn(async () => ({ id: 1, state: "normal" })),
        get: vi.fn(async (id: number) => ({ id, state: "normal" })),
        update: vi.fn(async () => undefined),
      },
    };

    vi.stubGlobal("chrome", chromeMock);
    vi.stubGlobal(
      "fetch",
      vi.fn(async () => ({ ok: true, status: 200, json: async () => ({ token: "test-only-secret-token", port: 17891 }) })),
    );
    vi.stubGlobal(
      "WebSocket",
      class {
        readyState = 0;
        addEventListener() {}
        send() {}
        close() {}
      },
    );
  });

  afterEach(() => {
    vi.clearAllTimers();
    vi.useRealTimers();
    vi.unstubAllGlobals();
  });

  async function startWorker() {
    await import("../src/background");
    await flush();
  }

  function injectedTabIds(): number[] {
    return chromeMock.scripting.executeScript.mock.calls
      .filter((call: [{ files: string[] }]) => call[0].files[0] === "dist/content.js")
      .map((call: [{ target: { tabId: number } }]) => call[0].target.tabId);
  }

  it("reinjects dist/content.js into open Meet, Zoom, and Teams tabs after a reload", async () => {
    await startWorker();
    expect(injectedTabIds().sort()).toEqual([2, 3, 4]);
    expect(chromeMock.tabs.sendMessage).toHaveBeenCalledWith(2, { type: "meet.query" });
    expect(liveScripts).toEqual(new Set([2, 3, 4]));
  });

  it("does not inject into tabs whose content script already answers", async () => {
    liveScripts = new Set([2, 3, 4]);
    await startWorker();
    expect(injectedTabIds()).toEqual([]);
  });

  it("reinjects when a later refresh finds a matching tab with no content script", async () => {
    liveScripts = new Set([2, 3, 4]);
    await startWorker();
    liveScripts.delete(3);
    chromeMock.scripting.executeScript.mockClear();
    chromeMock.tabs.onUpdated.emit(3, { status: "complete" }, tabs.find((tab) => tab.id === 3));
    await flush();
    expect(injectedTabIds()).toEqual([3]);
  });

  it("skips discarded tabs and does not retry a failed inject on every poll", async () => {
    tabs[1] = { ...tabs[1], discarded: true, status: "unloaded" };
    injectFailures.add(3);
    await startWorker();
    expect(injectedTabIds()).toEqual([3, 4]);

    chromeMock.scripting.executeScript.mockClear();
    chromeMock.alarms.onAlarm.emit({ name: "switchy-reconnect" });
    await flush();
    expect(injectedTabIds()).toEqual([]);

    injectFailures.delete(3);
    await vi.advanceTimersByTimeAsync(5000);
    chromeMock.alarms.onAlarm.emit({ name: "switchy-reconnect" });
    await flush();
    expect(injectedTabIds()).toEqual([3]);
  });

  it("injects a silent tab only once when two refreshes overlap", async () => {
    let release: (() => void) | undefined;
    chromeMock.scripting.executeScript.mockImplementation(
      ({ target, files }: { target: { tabId: number }; files: string[] }) => {
        if (files[0] !== "dist/content.js") return Promise.resolve([{ documentId: "panel" }]);
        if (target.tabId !== 2) {
          liveScripts.add(target.tabId);
          return Promise.resolve([{ documentId: `doc-${target.tabId}` }]);
        }
        return new Promise((resolve) => {
          release = () => {
            liveScripts.add(2);
            resolve([{ documentId: "doc-2" }]);
          };
        });
      },
    );

    await import("../src/background");
    await flush();
    chromeMock.runtime.onInstalled.emit();
    chromeMock.alarms.onAlarm.emit({ name: "switchy-reconnect" });
    await flush();
    expect(injectedTabIds().filter((id) => id === 2)).toEqual([2]);
    release?.();
    await flush();
    expect(liveScripts.has(2)).toBe(true);
    expect(injectedTabIds().filter((id) => id === 2)).toEqual([2]);
  });
});
