import {
  DEFAULT_HOST,
  DEFAULT_PORT,
  encodeMessage,
  helloMessage,
  meetStateMessage,
  parseMessage,
  type MeetCallState,
} from "@calldeck/protocol";

const BRIDGE_HTTP = `http://${DEFAULT_HOST}:${DEFAULT_PORT}`;
const RECONNECT_ALARM = "calldeck-reconnect";

let socket: WebSocket | null = null;
let token: string | null = null;
let connecting = false;
let lastState: MeetCallState | null = null;

async function fetchSession(): Promise<{ token: string; port: number }> {
  const response = await fetch(`${BRIDGE_HTTP}/v1/local-session`);
  if (!response.ok) {
    throw new Error(`CallDeck daemon session failed: ${response.status}`);
  }
  return (await response.json()) as { token: string; port: number };
}

async function findMeetTab(): Promise<chrome.tabs.Tab | null> {
  const tabs = await chrome.tabs.query({ url: "https://meet.google.com/*" });
  if (tabs.length === 0) return null;
  const active = tabs.find((tab) => tab.active) ?? tabs[0];
  return active ?? null;
}

async function sendToMeetTab(message: unknown): Promise<unknown> {
  const tab = await findMeetTab();
  if (!tab?.id) return null;
  try {
    return await chrome.tabs.sendMessage(tab.id, message);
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

async function refreshFromTab(): Promise<void> {
  const tab = await findMeetTab();
  if (!tab?.id) {
    publishState(null);
    return;
  }
  const state = (await sendToMeetTab({ type: "meet.query" })) as
    | { inCall: boolean; micMuted: boolean; cameraOff: boolean; title: string; url: string }
    | null;
  if (!state) {
    publishState(null);
    return;
  }
  publishState({
    tabId: tab.id,
    url: state.url || tab.url || "",
    title: state.title || tab.title || "Google Meet",
    inCall: Boolean(state.inCall),
    micMuted: Boolean(state.micMuted),
    cameraOff: Boolean(state.cameraOff),
    updatedAt: Date.now(),
  });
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
      void refreshFromTab();
    });
    ws.addEventListener("message", (event) => {
      try {
        const message = parseMessage(String(event.data));
        if (message.type === "meet.command") {
          void sendToMeetTab({ type: "meet.command", command: message.command }).then(() => {
            setTimeout(() => void refreshFromTab(), 200);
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
    void refreshFromTab();
  }
});

chrome.runtime.onMessage.addListener((message, sender) => {
  if (message?.type !== "meet.dom" || !sender.tab?.id) return;
  const state = message.state as {
    inCall: boolean;
    micMuted: boolean;
    cameraOff: boolean;
    title: string;
    url: string;
  };
  publishState({
    tabId: sender.tab.id,
    url: state.url,
    title: state.title,
    inCall: state.inCall,
    micMuted: state.micMuted,
    cameraOff: state.cameraOff,
    updatedAt: Date.now(),
  });
});

chrome.tabs.onRemoved.addListener(() => {
  void refreshFromTab();
});

chrome.tabs.onUpdated.addListener((_tabId, changeInfo, tab) => {
  if (tab.url?.startsWith("https://meet.google.com/") && changeInfo.status === "complete") {
    void refreshFromTab();
  }
});

void chrome.alarms.create(RECONNECT_ALARM, { periodInMinutes: 0.5 });
void connect();
