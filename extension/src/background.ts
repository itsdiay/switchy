import {
  DEFAULT_HOST,
  DEFAULT_PORT,
  encodeMessage,
  helloMessage,
  meetStateMessage,
  parseMessage,
  type MeetCallState,
  type WebCallApp,
  webCallApp,
} from "@switchy/protocol";
import { matchWebAdapter, WEB_TAB_PATTERNS, webAppTitle } from "./hosts";

const BRIDGE_HTTP = `http://${DEFAULT_HOST}:${DEFAULT_PORT}`;
const RECONNECT_ALARM = "switchy-reconnect";

let socket: WebSocket | null = null;
let token: string | null = null;
let connecting = false;
let lastState: MeetCallState | null = null;

interface TabDomState {
  app?: WebCallApp;
  inCall: boolean;
  micMuted: boolean;
  cameraOff: boolean;
  title: string;
  url: string;
}

async function fetchSession(): Promise<{ token: string; port: number }> {
  const response = await fetch(`${BRIDGE_HTTP}/v1/local-session`);
  if (!response.ok) {
    throw new Error(`Switchy daemon session failed: ${response.status}`);
  }
  return (await response.json()) as { token: string; port: number };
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

function publishState(state: MeetCallState | null): void {
  lastState = state;
  if (socket?.readyState === WebSocket.OPEN) {
    socket.send(encodeMessage(meetStateMessage(state)));
  }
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
    micMuted: Boolean(state.micMuted),
    cameraOff: Boolean(state.cameraOff),
    updatedAt: Date.now(),
  };
}

function pickBestState(states: MeetCallState[]): MeetCallState | null {
  if (states.length === 0) return null;
  const inCall = states.filter((state) => state.inCall);
  const pool = inCall.length > 0 ? inCall : states;
  return pool.sort((a, b) => b.updatedAt - a.updatedAt)[0] ?? null;
}

async function refreshFromTabs(): Promise<void> {
  const tabs = await matchingTabs();
  const states: MeetCallState[] = [];
  for (const tab of tabs) {
    if (!tab.id) continue;
    const state = (await sendToTab(tab.id, { type: "meet.query" })) as TabDomState | null;
    if (!state) continue;
    const callState = toCallState(tab, state);
    if (callState) states.push(callState);
  }
  publishState(pickBestState(states));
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

async function connect(): Promise<void> {
  if (connecting || socket?.readyState === WebSocket.OPEN) return;
  connecting = true;
  try {
    const session = await fetchSession();
    token = session.token;
    const ws = new WebSocket(`ws://${DEFAULT_HOST}:${session.port || DEFAULT_PORT}`);
    socket = ws;
    ws.addEventListener("open", () => {
      if (!token) return;
      ws.send(encodeMessage(helloMessage("extension", token, "meet-extension")));
      if (lastState) ws.send(encodeMessage(meetStateMessage(lastState)));
      void refreshFromTabs();
    });
    ws.addEventListener("message", (event) => {
      try {
        const message = parseMessage(String(event.data));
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
    ws.addEventListener("close", () => {
      socket = null;
    });
    ws.addEventListener("error", () => {
      ws.close();
    });
  } catch {
    socket = null;
  } finally {
    connecting = false;
  }
}

chrome.runtime.onInstalled.addListener(() => {
  void chrome.alarms.create(RECONNECT_ALARM, { periodInMinutes: 0.5 });
  void connect();
});

chrome.runtime.onStartup.addListener(() => {
  void connect();
});

chrome.alarms.onAlarm.addListener((alarm) => {
  if (alarm.name === RECONNECT_ALARM) {
    void connect();
    void refreshFromTabs();
  }
});

chrome.runtime.onMessage.addListener((message, sender) => {
  if (message?.type !== "meet.dom" || !sender.tab?.id) return;
  void refreshFromTabs();
});

chrome.tabs.onRemoved.addListener(() => {
  void refreshFromTabs();
});

chrome.tabs.onUpdated.addListener((_tabId, changeInfo, tab) => {
  if (matchWebAdapter(tab.url) && (changeInfo.status === "complete" || changeInfo.url)) {
    void refreshFromTabs();
  }
});

void chrome.alarms.create(RECONNECT_ALARM, { periodInMinutes: 0.5 });
void connect();
