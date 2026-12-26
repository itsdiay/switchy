import type { WebCallApp } from "@switchy/protocol";
import { APP_ICONS, CONTROL_ICONS, FRONT_PATH, MARK_PATH } from "./popup-icons";
import type { PopupRequest, PopupResponse, PopupState } from "./popup-protocol";

const SVG_NS = "http://www.w3.org/2000/svg";
const APP_NAMES: Record<WebCallApp, string> = {
  meet: "Google Meet",
  zoom: "Zoom Web",
  teams: "Teams Web",
};

function el<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  className = "",
  ...children: (Node | string)[]
): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  if (className) node.className = className;
  node.append(...children);
  return node;
}

function svg<K extends keyof SVGElementTagNameMap>(
  tag: K,
  attributes: Record<string, string | number>,
  ...children: SVGElement[]
): SVGElementTagNameMap[K] {
  const node = document.createElementNS(SVG_NS, tag);
  for (const [key, value] of Object.entries(attributes)) node.setAttribute(key, String(value));
  node.append(...children);
  return node;
}

function button(className: string, testId: string, ...children: (Node | string)[]): HTMLButtonElement {
  const node = el("button", className, ...children);
  node.type = "button";
  node.dataset.testid = testId;
  return node;
}

function setText(node: Node, text: string): void {
  if (node.textContent !== text) node.textContent = text;
}

const mark = svg(
  "svg",
  { viewBox: "0 0 128 128", role: "img", "aria-label": "Switchy, connected" },
  svg("rect", { width: 128, height: 128, rx: 32, fill: "#1D1D20" }),
  svg("rect", {
    x: 1.5,
    y: 1.5,
    width: 125,
    height: 125,
    rx: 30.5,
    fill: "none",
    stroke: "#FFFFFF",
    "stroke-opacity": 0.16,
    "stroke-width": 3,
  }),
  svg("path", { d: MARK_PATH, fill: "#FFFFFF", "fill-rule": "evenodd" }),
  svg("circle", { cx: 101, cy: 101, r: 31, fill: "none" }),
  svg("circle", { cx: 101, cy: 101, r: 21, fill: "none" }),
);

const statusDot = el("span", "status-dot");
statusDot.setAttribute("aria-hidden", "true");
const statusText = document.createTextNode("");
const status = el("span", "status", statusDot, statusText);
status.dataset.testid = "ext-status";
status.setAttribute("role", "status");

const appIcon = el("span", "app-icon");
appIcon.setAttribute("aria-hidden", "true");
const callTitle = el("span", "call-title");
const appName = el("span", "app-name");
const clock = el("span", "clock");

let state: PopupState = {
  connection: "connecting",
  port: null,
  tokenRejected: false,
  call: null,
  preferredStartMuted: false,
  idle: true,
};
let renderedApp: WebCallApp | null = null;
let actionPending = false;
let revision = 0;
let onFront: (() => void) | undefined;

const announcement = el("span", "sr-only");
announcement.setAttribute("role", "status");

function makeControl(kind: "mic" | "cam", name: string) {
  const path = svg("path", { "fill-rule": "evenodd" });
  const icon = svg("svg", { viewBox: "0 0 24 24" }, path);
  const disc = el("span", "disc", icon);
  disc.setAttribute("aria-hidden", "true");
  const label = el("span", "control-state");
  const node = button(
    "control",
    `ext-${kind}`,
    disc,
    el("span", "control-text", el("span", "control-name", name), label),
  );
  node.addEventListener("click", () => {
    if (!state.call) return;
    void act({
      type: kind === "mic" ? "popup.toggleMic" : "popup.toggleCamera",
      tabId: state.call.tabId,
    });
  });
  return {
    node,
    update(cut: boolean) {
      const text = cut ? (kind === "mic" ? "Muted" : "Off") : "On";
      node.setAttribute("aria-pressed", String(cut));
      node.setAttribute("aria-label", `${name}, ${text}`);
      disc.classList.toggle("off", cut);
      icon.setAttribute("width", cut ? "17" : "21");
      icon.setAttribute("height", cut ? "17" : "21");
      path.setAttribute("d", CONTROL_ICONS[kind][cut ? "off" : "on"]);
      path.setAttribute("fill", cut ? "#FF9497" : "#FFFFFF");
      setText(label, text);
    },
  };
}

const mic = makeControl("mic", "Mic");
const cam = makeControl("cam", "Camera");
const frontIcon = svg(
  "svg",
  { "aria-hidden": "true", width: 16, height: 16, viewBox: "0 0 24 24", fill: "none" },
  svg("path", {
    stroke: "currentColor",
    "stroke-linecap": "round",
    "stroke-linejoin": "round",
    "stroke-width": 1.8,
    d: FRONT_PATH,
  }),
);
const frontLabel = document.createTextNode("Bring tab to front");
const front = button("front", "ext-front", frontIcon, frontLabel);
front.addEventListener("click", () => {
  if (state.call && !state.call.inFront) {
    void act({ type: "popup.front", tabId: state.call.tabId });
  }
});

const callCard = el(
  "div",
  "call",
  el("div", "call-info", appIcon, el("span", "call-text", callTitle, appName), clock),
  el("div", "controls", mic.node, cam.node),
  front,
);
const emptyTitle = el("span", "empty-title");
const emptyText = el("span", "empty-text");
const startMute = button("start-mute", "ext-start-mute", "Next call starts unmuted");
startMute.addEventListener("click", () => {
  void act({ type: "popup.toggleStartMute" });
});
const empty = el("div", "empty", emptyTitle, emptyText, startMute);
const footerText = el("span", "footer-text");
const reconnect = button("reconnect", "ext-reconnect", "Reconnect");
reconnect.addEventListener("click", () => {
  if (actionPending) return;
  render({ ...state, connection: "connecting", call: null, tokenRejected: false });
  void act({ type: "popup.reconnect" });
});

const content = [
  el("div", "header", el("span", "mark", mark), el("span", "name", "Switchy"), status),
  callCard,
  empty,
  el("div", "footer", footerText, reconnect),
  announcement,
];

function updateClock(): void {
  const startedAt = state.call?.startedAt;
  if (startedAt == null) {
    setText(clock, "");
    return;
  }
  const seconds = Math.max(0, Math.floor((Date.now() - startedAt) / 1000));
  setText(clock, `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`);
}

function render(next: PopupState): void {
  state = next;
  const connected = next.connection === "connected";
  const connecting = next.connection === "connecting";
  const call = connected ? next.call : null;

  statusDot.classList.toggle("connected", connected);
  setText(
    statusText,
    connected ? "Connected to Switchy" : connecting ? "Connecting" : "Switchy app not running",
  );
  callCard.hidden = !call;
  empty.hidden = Boolean(call);

  if (call) {
    if (renderedApp !== call.app) {
      const icon = APP_ICONS[call.app];
      appIcon.replaceChildren(
        svg(
          "svg",
          { viewBox: "0 0 68 68", role: "img", "aria-label": call.app === "zoom" ? "Zoom" : call.app === "teams" ? "Microsoft Teams" : "Google Meet" },
          svg("rect", { width: 68, height: 68, rx: 16, fill: "#F4F4F6" }),
          svg(
            "g",
            { transform: icon.place },
            svg("path", { d: icon.glyph, fill: icon.color, "fill-rule": "evenodd" }),
          ),
        ),
      );
      renderedApp = call.app;
    }
    setText(callTitle, call.title);
    setText(appName, APP_NAMES[call.app]);
    mic.update(call.micMuted);
    cam.update(call.cameraOff);
    front.disabled = call.inFront;
    const label = call.inFront ? "Call tab is in front" : "Bring tab to front";
    if (frontLabel.data !== label) frontLabel.data = label;
    updateClock();
  } else {
    setText(
      emptyTitle,
      connected ? "No browser call active" : connecting ? "Looking for Switchy" : "Switchy isn’t open",
    );
    setText(
      emptyText,
      connected
        ? "Open Meet, Zoom or Teams in a tab."
        : connecting
          ? "This takes a second."
          : "Open it on this Mac, then reconnect.",
    );
  }

  startMute.hidden = !(connected && !call);
  startMute.classList.toggle("muted", next.preferredStartMuted === true);
  setText(startMute, next.preferredStartMuted ? "Next call starts muted" : "Next call starts unmuted");
  startMute.setAttribute("aria-pressed", String(next.preferredStartMuted === true));

  const connectionText = connected
    ? "Token accepted"
    : connecting
      ? "Trying"
      : next.tokenRejected
        ? "Token rejected"
        : "No answer";
  setText(footerText, next.port === null ? connectionText : `Port ${next.port} · ${connectionText}`);
  reconnect.classList.toggle("primary", next.connection === "disconnected");
}

async function send(request: PopupRequest): Promise<PopupResponse> {
  const response = (await chrome.runtime.sendMessage(request)) as PopupResponse | undefined;
  if (!response?.state) throw new Error("Extension background did not respond");
  return response;
}

function unavailable(): PopupState {
  return { connection: "disconnected", port: state.port, tokenRejected: false, call: null, preferredStartMuted: state.preferredStartMuted, idle: true };
}

async function act(request: PopupRequest): Promise<void> {
  if (actionPending) return;
  actionPending = true;
  revision++;
  setText(announcement, "");
  try {
    const response = await send(request);
    render(response.state);
    if (response.error) setText(announcement, response.error);
    else if (request.type === "popup.front") onFront?.();
  } catch {
    render(unavailable());
  } finally {
    actionPending = false;
    revision++;
  }
}

let polling = false;
async function poll(): Promise<void> {
  if (polling || actionPending) return;
  polling = true;
  const started = revision;
  try {
    const response = await send({ type: "popup.state" });
    if (started === revision && !actionPending) render(response.state);
  } catch {
    if (started === revision && !actionPending) render(unavailable());
  } finally {
    polling = false;
  }
}

/** Shows the popup in `root` and keeps it current. Returns a function that stops the updates. */
export function startPopup(root: HTMLElement, options: { onFront?: () => void } = {}): () => void {
  onFront = options.onFront;
  root.append(...content);
  render(state);
  void poll();
  const onFocus = () => void poll();
  const pollTimer = window.setInterval(() => void poll(), 500);
  const clockTimer = window.setInterval(updateClock, 250);
  window.addEventListener("focus", onFocus);
  return () => {
    window.clearInterval(pollTimer);
    window.clearInterval(clockTimer);
    window.removeEventListener("focus", onFocus);
  };
}
