import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

type Listener = (
  message: { type?: string; command?: string },
  sender: unknown,
  sendResponse: (response?: unknown) => void,
) => boolean;

class FakeObserver {
  static instances: FakeObserver[] = [];
  disconnected = false;
  constructor(readonly callback: () => void) {
    FakeObserver.instances.push(this);
  }
  observe(): void {}
  disconnect(): void {
    this.disconnected = true;
  }
}

describe("content script reinjection", () => {
  let listeners: Listener[];
  let activeIntervals: Set<unknown>;
  let sendMessage: ReturnType<typeof vi.fn>;

  beforeEach(() => {
    vi.resetModules();
    vi.useFakeTimers();
    FakeObserver.instances = [];
    listeners = [];
    activeIntervals = new Set();
    sendMessage = vi.fn(async () => undefined);

    const documentElement = {};
    vi.stubGlobal("document", {
      documentElement,
      title: "Standup",
      body: { textContent: "" },
      querySelector: () => null,
      querySelectorAll: () => [],
    });
    vi.stubGlobal("location", { href: "https://meet.google.com/abc-defg-hij" });
    vi.stubGlobal("MutationObserver", FakeObserver);
    vi.stubGlobal("chrome", {
      runtime: {
        id: "switchy",
        sendMessage,
        onMessage: {
          addListener(listener: Listener) {
            listeners.push(listener);
          },
          removeListener(listener: Listener) {
            listeners = listeners.filter((item) => item !== listener);
          },
        },
      },
    });

    const realSetInterval = globalThis.setInterval.bind(globalThis);
    const realClearInterval = globalThis.clearInterval.bind(globalThis);
    vi.spyOn(globalThis, "setInterval").mockImplementation(((handler: TimerHandler, timeout?: number) => {
      const id = realSetInterval(handler, timeout);
      activeIntervals.add(id);
      return id;
    }) as typeof setInterval);
    vi.spyOn(globalThis, "clearInterval").mockImplementation(((id?: unknown) => {
      if (id !== undefined) activeIntervals.delete(id);
      realClearInterval(id as Parameters<typeof clearInterval>[0]);
    }) as typeof clearInterval);
  });

  afterEach(() => {
    const world = globalThis as typeof globalThis & { __switchyCallContent?: { stop: () => void } };
    world.__switchyCallContent?.stop();
    delete world.__switchyCallContent;
    vi.unstubAllGlobals();
    vi.useRealTimers();
    vi.restoreAllMocks();
  });

  it("replaces the previous observer, timer, and listener when started again", async () => {
    const { startContentScript } = await import("../src/content");
    expect(FakeObserver.instances).toHaveLength(1);
    expect(listeners).toHaveLength(1);
    expect(activeIntervals.size).toBe(1);
    expect(sendMessage).toHaveBeenCalledTimes(1);

    const firstObserver = FakeObserver.instances[0]!;
    const firstListener = listeners[0]!;
    startContentScript();

    expect(firstObserver.disconnected).toBe(true);
    expect(FakeObserver.instances).toHaveLength(2);
    expect(FakeObserver.instances[1]!.disconnected).toBe(false);
    expect(listeners).toEqual([expect.any(Function)]);
    expect(listeners[0]).not.toBe(firstListener);
    expect(activeIntervals.size).toBe(1);

    const query = vi.fn();
    expect(listeners[0]!({ type: "meet.query" }, {}, query)).toBe(true);
    expect(query).toHaveBeenCalledWith(
      expect.objectContaining({ app: "meet", url: "https://meet.google.com/abc-defg-hij" }),
    );

    const stale = vi.fn();
    expect(firstListener({ type: "meet.query" }, {}, stale)).toBe(false);
    expect(stale).not.toHaveBeenCalled();
  });

  it("tears down the timer, observer, listener, and handle when the extension context is invalidated", async () => {
    const { startContentScript } = await import("../src/content");
    expect(FakeObserver.instances).toHaveLength(1);
    expect(listeners).toHaveLength(1);
    expect(activeIntervals.size).toBe(1);

    const observer = FakeObserver.instances[0]!;
    const chromeRuntime = (globalThis as unknown as { chrome: { runtime: { id?: string } } }).chrome.runtime;
    delete chromeRuntime.id;
    sendMessage.mockImplementation(() => {
      throw new Error("Extension context invalidated.");
    });

    expect(() => vi.advanceTimersByTime(1000)).not.toThrow();

    expect(observer.disconnected).toBe(true);
    expect(activeIntervals.size).toBe(0);
    expect(listeners).toHaveLength(0);
    expect((globalThis as typeof globalThis & { __switchyCallContent?: unknown }).__switchyCallContent).toBeUndefined();

    sendMessage.mockClear();
    observer.callback();
    vi.advanceTimersByTime(2000);
    expect(sendMessage).not.toHaveBeenCalled();

    startContentScript();
  });
});
