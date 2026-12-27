import {
  DEFAULT_HOST,
  DEFAULT_PORT,
  encodeMessage,
  helloMessage,
  meetStateMessage,
  commandMessage,
  parseMessage,
  type AggregatedState,
  type CommandName,
  type DetectedTab,
  type MeetCallState,
  type WebCallApp,
  webCallApp,
} from "@switchy/protocol";
import { matchWebAdapter, WEB_TAB_PATTERNS, webAppTitle } from "./hosts";
import type { PopupConnection, PopupRequest, PopupResponse, PopupState } from "./popup-protocol";
import { callTiles, desktopCall } from "./tiles";

const BRIDGE_HTTP = `http://${DEFAULT_HOST}:${DEFAULT_PORT}`;
const RECONNECT_ALARM = "switchy-reconnect";
const CONNECT_TIMEOUT_MS = 5000;
const COMMAND_TIMEOUT_MS = 2000;
const CONTENT_SCRIPT = "dist/content.js";
const INJECT_RETRY_MS = 5000;
const WEB_LABELS: Record<WebCallApp, string> = { meet: "Google Meet", zoom: "Zoom Web", teams: "Teams Web" };

let socket: WebSocket | null = null;
let daemonSnapshot: AggregatedState | null = null;
let commandDone: (() => void) | null = null;
let token: string | null = null;
let connection: PopupConnection = "connecting";
let port: number | null = null;
let tokenRejected = false;
let connectionAttempt: Promise<void> | null = null;
let detachConnection: (() => void) | null = null;
let lastState: MeetCallState | null = null;
let lastTabs: DetectedTab[] = [];
let refreshSequence = 0;
let appliedRefresh = 0;
let daemonCall: { tabId: number; startedAt: number | null; title: string | null } | null = null;
const localCallStarts = new Map<number, number>();
const injectBlockedUntil = new Map<number, number>();
const injectingTabs = new Map<number, Promise<boolean>>();

interface TabDomState {
  app?: WebCallApp;
  inCall: boolean;
  lobby?: boolean;
  micMuted: boolean;
  cameraOff: boolean;
  title: string;
  url: string;
}

function isConnected(): boolean {
  return connection === "connected" && socket?.readyState === WebSocket.OPEN;
}

let toolbarState: string | null = null;
let toolbarQueue: Promise<void> = Promise.resolve();

function updateToolbar(force = false): void {
  const state = !isConnected() ? "disconnected" : lastState?.inCall ? "in-call" : "connected";
  if (!force && state === toolbarState) return;
  toolbarState = state;
  const title = {
    connected: "Switchy, connected",
    "in-call": "Switchy, call active",
    disconnected: "Switchy, disconnected",
  }[state];
  toolbarQueue = toolbarQueue
    .then(async () => {
      await chrome.action.setIcon({
        path: {
          16: `/icons/${state}-16.png`,
          24: `/icons/${state}-24.png`,
          32: `/icons/${state}-32.png`,
        },
      });
      await chrome.action.setTitle({ title });
    })
    .catch(() => {
      toolbarState = null;
    });
}

const restoredPort: Promise<void> = chrome.storage.session
  .get("switchyPort")
  .then((stored) => {
    const value: unknown = stored.switchyPort;
    if (port === null && isPort(value)) port = value;
  })
  .catch(() => undefined);

function isPort(value: unknown): value is number {
  return typeof value === "number" && Number.isInteger(value) && value > 0 && value <= 65535;
}

class SessionError extends Error {
  constructor(readonly rejected: boolean) {
    super("Switchy daemon session failed");
  }
}

async function fetchSession(signal: AbortSignal): Promise<{ token: string; port: number }> {
  const response = await fetch(`${BRIDGE_HTTP}/v1/local-session`, { signal, cache: "no-store" });
  if (!response.ok) {
    throw new SessionError(response.status === 401 || response.status === 403);
  }
  const session = (await response.json()) as { token: string; port: number };
  if (!isPort(session.port)) throw new Error("Switchy daemon session has no valid port");
  return session;
}

async function matchingTabs(): Promise<chrome.tabs.Tab[]> {
  const tabs = await chrome.tabs.query({ url: [...WEB_TAB_PATTERNS] });
  return tabs.filter((tab) => matchWebAdapter(tab.url) !== null);
}

async function sendToTab(tabId: number, message: unknown): Promise<unknown> {
  try {
    return await chrome.tabs.sendMessage(tabId, message);
  } catch {
    return null;
  }
}

async function queryTab(tabId: number): Promise<{ responded: boolean; state: TabDomState | null }> {
  try {
    const state = (await chrome.tabs.sendMessage(tabId, { type: "meet.query" })) as TabDomState | null;
    return { responded: true, state: state ?? null };
  } catch {
    return { responded: false, state: null };
  }
}

function canInjectTab(tab: chrome.tabs.Tab): boolean {
  if (!tab.id) return false;
  if (tab.discarded || tab.status === "unloaded") return false;
  return Date.now() >= (injectBlockedUntil.get(tab.id) ?? 0);
}

async function injectContentScript(tab: chrome.tabs.Tab): Promise<boolean> {
  if (!tab.id) return false;
  const pending = injectingTabs.get(tab.id);
  if (pending) return pending;
  if (!canInjectTab(tab)) return false;

  const tabId = tab.id;
  const attempt = Promise.resolve().then(async () => {
    try {
      await chrome.scripting.executeScript({
        target: { tabId },
        files: [CONTENT_SCRIPT],
      });
      injectBlockedUntil.delete(tabId);
      return true;
    } catch {
      injectBlockedUntil.set(tabId, Date.now() + INJECT_RETRY_MS);
      return false;
    } finally {
      injectingTabs.delete(tabId);
    }
  });
  injectingTabs.set(tabId, attempt);
  return attempt;
}

/** Reads call state from a matching tab, reinjecting the content script if it is gone. */
async function readTabState(tab: chrome.tabs.Tab): Promise<TabDomState | null> {
  if (!tab.id) return null;
  const first = await queryTab(tab.id);
  if (first.responded) return first.state;
  if (!(await injectContentScript(tab))) return null;
  const second = await queryTab(tab.id);
  if (second.responded) return second.state;
  injectBlockedUntil.set(tab.id, Date.now() + INJECT_RETRY_MS);
  return null;
}

function publishState(state: MeetCallState | null, tabs: DetectedTab[]): void {
  lastState = state;
  lastTabs = tabs;
  updateToolbar();
  if (isConnected() && socket) {
    socket.send(encodeMessage(meetStateMessage(state, tabs)));
  }
}

function sameCallState(a: MeetCallState | null, b: MeetCallState | null): boolean {
  if (!a || !b) return a === b;
  return (
    a.app === b.app &&
    a.tabId === b.tabId &&
    a.url === b.url &&
    a.title === b.title &&
    a.inCall === b.inCall &&
    Boolean(a.lobby) === Boolean(b.lobby) &&
    a.micMuted === b.micMuted &&
    a.cameraOff === b.cameraOff
  );
}

function toCallState(tab: chrome.tabs.Tab, state: TabDomState): MeetCallState | null {
  if (!tab.id) return null;
  const app = state.app ?? matchWebAdapter(state.url || tab.url) ?? "meet";
  return {
    app,
    tabId: tab.id,
    url: state.url || tab.url || "",
    title: state.title || tab.title || webAppTitle(app),
    inCall: Boolean(state.inCall),
    lobby: Boolean(state.lobby) && !state.inCall,
    micMuted: Boolean(state.micMuted),
    cameraOff: Boolean(state.cameraOff),
    updatedAt: Date.now(),
  };
}

function pickBestState(states: MeetCallState[]): MeetCallState | null {
  if (states.length === 0) return null;
  const inCall = states.filter((state) => state.inCall);
  const lobby = states.filter((state) => state.lobby && !state.inCall);
  const pool = inCall.length > 0 ? inCall : lobby.length > 0 ? lobby : states;
  return pool.sort((a, b) => b.updatedAt - a.updatedAt)[0] ?? null;
}

async function refreshFromTabs(onlyPublishChanges = false): Promise<void> {
  const sequence = ++refreshSequence;
  const tabs = await matchingTabs();
  const states: MeetCallState[] = [];
  const detected: DetectedTab[] = [];
  for (const tab of tabs) {
    if (!tab.id) continue;
    const state = await readTabState(tab);
    const app = state?.app ?? matchWebAdapter(tab.url) ?? "meet";
    detected.push({
      tabId: tab.id,
      app,
      title: state?.title || tab.title || webAppTitle(app),
      status: state?.inCall ? "in-call" : state?.lobby ? "lobby" : "idle",
    });
    if (!state) continue;
    const callState = toCallState(tab, state);
    if (callState) states.push(callState);
  }
  if (sequence < appliedRefresh) return;
  appliedRefresh = sequence;
  const active = new Set(states.filter((state) => state.inCall).map((state) => state.tabId));
  for (const tabId of localCallStarts.keys()) {
    if (!active.has(tabId)) localCallStarts.delete(tabId);
  }
  for (const tabId of active) {
    if (!localCallStarts.has(tabId)) localCallStarts.set(tabId, Date.now());
  }
  if (daemonCall && !active.has(daemonCall.tabId)) daemonCall = null;
  const next = pickBestState(states);
  if (onlyPublishChanges && sameCallState(lastState, next) && JSON.stringify(lastTabs) === JSON.stringify(detected)) return;
  publishState(next, detected);
}

async function tabForCommand(app?: WebCallApp): Promise<chrome.tabs.Tab | null> {
  const wanted = app ?? (lastState ? webCallApp(lastState) : undefined);
  const tabs = await matchingTabs();
  const ranked = tabs.filter((tab) => {
    const adapter = matchWebAdapter(tab.url);
    return wanted ? adapter === wanted : adapter !== null;
  });
  if (lastState?.tabId) {
    const current = ranked.find((tab) => tab.id === lastState?.tabId);
    if (current) return current;
  }
  return ranked.find((tab) => tab.active) ?? ranked[0] ?? null;
}

function receiveSnapshot(snapshot: AggregatedState): void {
  daemonSnapshot = snapshot;
  if (snapshot.preview || !lastState?.inCall) return;
  const app = webCallApp(lastState);
  if (
    snapshot.status === "in-call" &&
    snapshot.callLocation === "web" &&
    snapshot.source === app
  ) {
    daemonCall = {
      tabId: lastState.tabId,
      startedAt:
        typeof snapshot.startedAt === "number" && Number.isFinite(snapshot.startedAt)
          ? snapshot.startedAt
          : null,
      title: typeof snapshot.callTitle === "string" && snapshot.callTitle ? snapshot.callTitle : null,
    };
  }
}

function connect(): Promise<void> {
  if (connectionAttempt) return connectionAttempt;
  if (isConnected()) return Promise.resolve();

  connection = "connecting";
  tokenRejected = false;
  updateToolbar();

  const attempt = new Promise<void>((resolve) => {
    const controller = new AbortController();
    let ws: WebSocket | null = null;
    let settled = false;
    let ended = false;

    const settle = () => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      if (connectionAttempt === attempt) connectionAttempt = null;
      resolve();
    };

    const fail = (rejected = false) => {
      if (ended) return;
      ended = true;
      controller.abort();
      if (ws) {
        if (socket === ws) socket = null;
        try {
          ws.close();
        } catch {
          // The socket may already be closed.
        }
      }
      connection = "disconnected";
      tokenRejected = rejected;
      daemonCall = null;
      updateToolbar();
      settle();
    };

    const timer = setTimeout(() => fail(), CONNECT_TIMEOUT_MS);
    detachConnection = () => {
      ended = true;
      controller.abort();
      settle();
    };

    void (async () => {
      try {
        const session = await fetchSession(controller.signal);
        if (ended) return;
        token = session.token;
        port = session.port;
        void chrome.storage.session.set({ switchyPort: session.port }).catch(() => undefined);
        const current = new WebSocket(`ws://${DEFAULT_HOST}:${session.port}`);
        ws = current;
        socket = current;

        current.addEventListener("open", () => {
          if (ended || socket !== current) return;
          if (!token) {
            fail();
            return;
          }
          try {
            current.send(encodeMessage(helloMessage("extension", token, "meet-extension")));
          } catch {
            fail();
          }
        });

        current.addEventListener("message", (event) => {
          if (ended || socket !== current) return;
          try {
            const message = parseMessage(String(event.data));
            if (message.type === "error" && connection !== "connected") {
              fail(message.error === "invalid token");
              return;
            }
            if (message.type === "ack" && connection !== "connected") {
              if (!message.ok) {
                fail(true);
                return;
              }
              connection = "connected";
              tokenRejected = false;
              updateToolbar();
              settle();
              if (lastState) current.send(encodeMessage(meetStateMessage(lastState, lastTabs)));
              void refreshFromTabs();
              return;
            }
            if (connection !== "connected") return;
            if (message.type === "error" && message.error === "invalid token") {
              fail(true);
              return;
            }
            if (message.type === "ack") commandDone?.();
            if (message.type === "snapshot") {
              receiveSnapshot(message.snapshot);
            }
            if (message.type === "meet.command" && message.command === "focusTab") {
              if (message.tabId !== undefined) void focusCallTab(message.tabId).catch(() => refreshFromTabs());
              return;
            }
            if (message.type === "meet.command") {
              void tabForCommand(message.app).then((tab) => {
                if (!tab?.id) return;
                return sendToTab(tab.id, { type: "meet.command", command: message.command }).then(() => {
                  setTimeout(() => void refreshFromTabs(), 200);
                });
              });
            }
          } catch {
            // Ignore malformed daemon messages.
          }
        });
        current.addEventListener("close", () => fail());
        current.addEventListener("error", () => fail());
      } catch (error) {
        fail(error instanceof SessionError && error.rejected);
      }
    })();
  });

  connectionAttempt = attempt;
  void attempt.finally(() => {
    if (connectionAttempt === attempt) connectionAttempt = null;
  });
  return attempt;
}

async function reconnect(): Promise<void> {
  if (connectionAttempt) return connectionAttempt;
  if (socket) {
    const previous = socket;
    detachConnection?.();
    detachConnection = null;
    socket = null;
    connection = "connecting";
    daemonCall = null;
    updateToolbar();
    // Wait for the old connection to close so the daemon cannot clear the new session.
    await new Promise<void>((resolve) => {
      const done = () => {
        clearTimeout(timer);
        resolve();
      };
      const timer = setTimeout(done, 500);
      previous.addEventListener("close", done, { once: true });
      try {
        previous.close();
      } catch {
        done();
      }
      if (previous.readyState === WebSocket.CLOSED) done();
    });
  }
  return connect();
}

let reconnecting: Promise<void> | null = null;

function reconnectNow(): Promise<void> {
  if (reconnecting) return reconnecting;
  reconnecting = reconnect().finally(() => {
    reconnecting = null;
  });
  return reconnecting;
}

async function bringToFront(tabId: number): Promise<void> {
  const tab = await chrome.tabs.update(tabId, { active: true });
  const windowId = tab?.windowId ?? (await chrome.tabs.get(tabId)).windowId;
  const window = await chrome.windows.get(windowId);
  await chrome.windows.update(
    windowId,
    window.state === "minimized" ? { state: "normal", focused: true } : { focused: true },
  );
}

/** Asked for by the Mac app. Another browser's extension can get the same request, so check the tab. */
async function focusCallTab(tabId: number): Promise<void> {
  if (matchWebAdapter((await chrome.tabs.get(tabId)).url)) await bringToFront(tabId);
}

async function isTabInFront(tab: chrome.tabs.Tab): Promise<boolean> {
  if (!tab.active) return false;
  try {
    const window = await chrome.windows.getLastFocused();
    return window.id === tab.windowId && window.state !== "minimized";
  } catch {
    return false;
  }
}

async function readPopupState(refresh = true): Promise<PopupState> {
  await restoredPort;
  if (refresh) await refreshFromTabs(true);
  const current = lastState;
  const visibleConnection: PopupConnection =
    reconnecting || connection === "connecting"
      ? "connecting"
      : isConnected()
        ? "connected"
        : "disconnected";
  const base = { connection: visibleConnection, port, tokenRejected };
  if (visibleConnection !== "connected") return { ...base, call: null, tiles: null };

  let call: PopupState["call"] = null;
  let controls = {
    micMuted: daemonSnapshot?.micMuted ?? false,
    cameraOff: daemonSnapshot?.cameraOff ?? true,
    cameraAvailable: daemonSnapshot?.cameraAvailable ?? false,
  };
  const lobby = Boolean(current?.lobby) && !current?.inCall;
  if (current && (current.inCall || lobby)) {
    try {
      const tab = await chrome.tabs.get(current.tabId);
      const app = webCallApp(current);
      const daemon = daemonCall?.tabId === current.tabId ? daemonCall : null;
      call = {
        app,
        label: WEB_LABELS[app],
        tabId: current.tabId,
        title: daemon?.title || current.title || webAppTitle(app),
        startedAt: current.inCall ? (daemon?.startedAt ?? localCallStarts.get(current.tabId) ?? null) : null,
        inFront: await isTabInFront(tab),
        incoming: false,
        ...(lobby ? { lobby: true } : {}),
      };
      controls = { micMuted: current.micMuted, cameraOff: current.cameraOff, cameraAvailable: true };
    } catch {
      call = null;
    }
  }
  call ??= desktopCall(daemonSnapshot);
  return { ...base, call, tiles: callTiles(call, controls, daemonSnapshot, Date.now()) };
}

/** Sends a command to the Mac app and waits until it has been handled. */
async function sendDaemonCommand(command: CommandName): Promise<boolean> {
  const current = socket;
  if (!isConnected() || !current) return false;
  return new Promise<boolean>((resolve) => {
    const finish = (ok: boolean) => {
      clearTimeout(timer);
      commandDone = null;
      resolve(ok);
    };
    const timer = setTimeout(() => finish(false), COMMAND_TIMEOUT_MS);
    commandDone = () => finish(true);
    current.send(encodeMessage(commandMessage(command)));
  });
}

async function pressTile(message: Extract<PopupRequest, { type: "popup.press" }>): Promise<string | undefined> {
  const { call, tiles } = await readPopupState();
  if (!tiles || tiles.call.kind !== message.kind || (call?.tabId ?? null) !== message.tabId) {
    return "The call has changed. Try again.";
  }
  if (message.control === "camera" && !tiles.camera.available) return "This call has no camera.";
  if (call?.tabId != null) {
    const command = {
      call: call.lobby ? "join" : "leaveCall",
      mic: "toggleMic",
      camera: "toggleCamera",
    }[message.control];
    const result = (await sendToTab(call.tabId, { type: "meet.command", command })) as { ok?: boolean } | null;
    if (result?.ok !== true) return "Could not change the call controls.";
    await new Promise((resolve) => setTimeout(resolve, 200));
    await refreshFromTabs(true);
    return undefined;
  }
  const callCommand = { join: "joinMeeting", start: "joinMeeting", answer: "answerCall", leave: "leaveCall" } as const;
  const command =
    message.control === "call"
      ? callCommand[tiles.call.kind]
      : message.control === "mic"
        ? "toggleMic"
        : "toggleCamera";
  return (await sendDaemonCommand(command)) ? undefined : "Switchy did not respond.";
}

async function handlePopupMessage(message: PopupRequest): Promise<PopupResponse> {
  let ok = true;
  let error: string | undefined;
  try {
    switch (message.type) {
      case "popup.state":
        break;
      case "popup.press":
        error = await pressTile(message);
        ok = !error;
        break;
      case "popup.reconnect":
        await reconnectNow();
        ok = isConnected();
        break;
      case "popup.front": {
        await refreshFromTabs(true);
        const current = lastState;
        if (
          !isConnected() ||
          !(current?.inCall || current?.lobby) ||
          typeof message.tabId !== "number" ||
          current.tabId !== message.tabId
        ) {
          ok = false;
          error = "The call is no longer available.";
          break;
        }
        await bringToFront(current.tabId);
        break;
      }
      default:
        ok = false;
        error = "Unknown popup request.";
    }
    const state = await readPopupState(message.type === "popup.state");
    return error ? { ok, state, error } : { ok, state };
  } catch {
    const state: PopupState = {
      connection: connection === "connecting" ? "connecting" : "disconnected",
      port,
      tokenRejected,
      call: null,
      tiles: null,
    };
    return { ok: false, state, error: "Could not read the extension state." };
  }
}

function isPopupSender(sender: chrome.runtime.MessageSender): boolean {
  if (sender.id !== chrome.runtime.id || !sender.url) return false;
  const popup = chrome.runtime.getURL("popup.html");
  return sender.url === popup || sender.url.startsWith(`${popup}?`) || sender.url.startsWith(`${popup}#`);
}

const PANEL_KEY = "switchyPanelDocument";
let openingPanel: Promise<void> = Promise.resolve();

/** Shows the panel in the page, or the browser's own popup where extensions cannot run. */
async function openPanel(tab: chrome.tabs.Tab): Promise<void> {
  try {
    if (!tab.id) throw new Error("No tab");
    const [result] = await chrome.scripting.executeScript({
      target: { tabId: tab.id },
      files: ["dist/panel.js"],
    });
    await chrome.storage.session.set({ [PANEL_KEY]: result?.documentId });
  } catch {
    await openNativePopup();
  }
}

async function openNativePopup(): Promise<void> {
  try {
    await chrome.action.setPopup({ popup: "popup.html" });
    await chrome.action.openPopup();
  } catch {
    await chrome.windows.create({ url: "popup.html", type: "popup", width: 356, height: 330 });
  } finally {
    await chrome.action.setPopup({ popup: "" });
  }
}

/** Only the document the user last opened the panel in may send popup messages. */
async function isPanelSender(sender: chrome.runtime.MessageSender): Promise<boolean> {
  if (sender.id !== chrome.runtime.id || !sender.tab || !sender.documentId) return false;
  await openingPanel;
  const stored = await chrome.storage.session.get(PANEL_KEY);
  return stored[PANEL_KEY] === sender.documentId;
}

chrome.action.onClicked.addListener((tab) => {
  openingPanel = openPanel(tab).catch(() => undefined);
});

chrome.runtime.onInstalled.addListener(() => {
  void chrome.alarms.create(RECONNECT_ALARM, { periodInMinutes: 0.5 });
  updateToolbar(true);
  void connect();
  void refreshFromTabs();
});

chrome.runtime.onStartup.addListener(() => {
  updateToolbar(true);
  void connect();
  void refreshFromTabs();
});

chrome.alarms.onAlarm.addListener((alarm) => {
  if (alarm.name === RECONNECT_ALARM) {
    updateToolbar(true);
    if (!reconnecting) void connect();
    void refreshFromTabs();
  }
});

chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  if (typeof message?.type === "string" && message.type.startsWith("popup.")) {
    void (async () => {
      const allowed = isPopupSender(sender) || (await isPanelSender(sender));
      sendResponse(allowed ? await handlePopupMessage(message as PopupRequest) : undefined);
    })();
    return true;
  }
  if (message?.type !== "meet.dom" || !sender.tab?.id) return;
  void refreshFromTabs();
  return false;
});

chrome.tabs.onRemoved.addListener((tabId) => {
  injectBlockedUntil.delete(tabId);
  injectingTabs.delete(tabId);
  void refreshFromTabs();
});

chrome.tabs.onUpdated.addListener((tabId, changeInfo, tab) => {
  if (changeInfo.status === "complete" || changeInfo.url) {
    injectBlockedUntil.delete(tabId);
  }
  if (
    (matchWebAdapter(tab.url) || lastTabs.some((item) => item.tabId === tabId)) &&
    (changeInfo.status === "complete" || changeInfo.url)
  ) {
    void refreshFromTabs();
  }
});

updateToolbar(true);
void chrome.alarms.create(RECONNECT_ALARM, { periodInMinutes: 0.5 });
void connect();
void refreshFromTabs();
