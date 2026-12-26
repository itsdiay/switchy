import type { CallApp } from "@switchy/protocol";
import {
  APP_ICONS,
  CALENDAR_PATH,
  CONTROL_ICONS,
  FRONT_PATH,
  MARK_PATH,
  PHONE_PATH,
  PLUS_PATH,
} from "./popup-icons";
import type { PopupControl, PopupRequest, PopupResponse, PopupState, PopupTiles } from "./popup-protocol";

const SVG_NS = "http://www.w3.org/2000/svg";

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
  svg(
    "defs",
    {},
    svg(
      "linearGradient",
      { id: "mark-fade", gradientUnits: "userSpaceOnUse", x1: 35.74, y1: 76.95, x2: 104.04, y2: 41.63 },
      svg("stop", { offset: 0.12, "stop-color": "#F4F5F6" }),
      svg("stop", { offset: 0.95, "stop-color": "#F4F5F6", "stop-opacity": 0.3 }),
    ),
  ),
  svg("rect", { width: 128, height: 128, rx: 29.5, fill: "#0C0E11" }),
  svg("path", { d: MARK_PATH, fill: "url(#mark-fade)", "fill-rule": "evenodd" }),
  svg("circle", { cx: 83.43, cy: 56.35, r: 18.25, fill: "#78B2FF" }),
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
  tiles: null,
};
let renderedApp: CallApp | null = null;
let actionPending = false;
let revision = 0;
let onFront: (() => void) | undefined;

const announcement = el("span", "sr-only");
announcement.setAttribute("role", "status");

function glyph(path: string, size: number, color: string): SVGSVGElement {
  return svg(
    "svg",
    { viewBox: "0 0 24 24", width: size, height: size },
    svg("path", { d: path, fill: color, "fill-rule": "evenodd" }),
  );
}

function appLogo(app: CallApp): SVGSVGElement {
  const icon = APP_ICONS[app];
  return svg(
    "svg",
    { viewBox: "0 0 68 68" },
    svg("rect", { width: 68, height: 68, rx: 16, fill: "#F4F4F6" }),
    svg("g", { transform: icon.place }, svg("path", { d: icon.glyph, fill: icon.color, "fill-rule": "evenodd" })),
  );
}

function makeTile(control: PopupControl, testId: string, name: string) {
  const icon = el("span", "tile-icon");
  icon.setAttribute("aria-hidden", "true");
  const title = el("span", "tile-name", name);
  const detail = el("span", "tile-detail");
  const node = button("tile", testId, icon, title, detail);
  let drawn = "";
  node.addEventListener("click", () => {
    if (!state.tiles) return;
    void act({
      type: "popup.press",
      control,
      kind: state.tiles.call.kind,
      tabId: state.call?.tabId ?? null,
    });
  });
  return {
    node,
    update(next: { name: string; detail: string; hint?: string; look: string; draw: () => Node }) {
      setText(title, next.name);
      setText(detail, next.detail);
      const label = [next.name, next.detail, next.hint].filter(Boolean).join(", ");
      if (node.getAttribute("aria-label") !== label) node.setAttribute("aria-label", label);
      node.title = next.hint ?? "";
      if (drawn === next.look) return;
      drawn = next.look;
      icon.replaceChildren(next.draw());
    },
  };
}

function disc(className: string, path: string, color: string): HTMLElement {
  return el("span", `disc ${className}`, glyph(path, 17, color));
}

const callTile = makeTile("call", "ext-call", "Join");
const mic = makeTile("mic", "ext-mic", "Mic");
const cam = makeTile("camera", "ext-cam", "Camera");
const tiles = el("div", "tiles", callTile.node, mic.node, cam.node);

const CALL_TILES = { join: "Join", start: "Start", answer: "Answer", leave: "Leave" } as const;

function drawCallIcon({ kind, app }: PopupTiles["call"]): Node {
  if (kind === "join") return glyph(CALENDAR_PATH, 24, "#4DA8FF");
  if (kind === "leave") return disc("leave", PHONE_PATH, "#FFFFFF");
  const badge =
    kind === "start"
      ? el("span", "badge start", glyph(PLUS_PATH, 11, "#04182B"))
      : el("span", "badge answer", glyph(PHONE_PATH, 11, "#06200F"));
  return el("span", "tile-app", appLogo(app), badge);
}

function renderTiles(next: PopupTiles): void {
  callTile.update({
    name: CALL_TILES[next.call.kind],
    detail: next.call.detail,
    hint: next.call.hint,
    look: `${next.call.kind} ${next.call.app}`,
    draw: () => drawCallIcon(next.call),
  });
  const cuttable = (kind: "mic" | "cam", name: string, detail: string, cut: boolean, available = true) => ({
    name,
    detail,
    look: `${cut} ${available}`,
    draw: () =>
      cut
        ? disc("off", CONTROL_ICONS[kind].off, "#FF9497")
        : glyph(CONTROL_ICONS[kind].on, 24, available ? "#FFFFFF" : "#77777F"),
  });
  mic.update(cuttable("mic", "Mic", next.mic.detail, next.mic.cut));
  cam.update(cuttable("cam", "Camera", next.camera.detail, next.camera.cut, next.camera.available));
  mic.node.setAttribute("aria-pressed", String(next.mic.cut));
  cam.node.setAttribute("aria-pressed", String(next.camera.cut));
  cam.node.disabled = !next.camera.available;
}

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
  if (state.call?.tabId != null && !state.call.inFront) {
    void act({ type: "popup.front", tabId: state.call.tabId });
  }
});

const callInfo = el(
  "div",
  "call-info",
  appIcon,
  el("span", "call-text", callTitle, appName),
  clock,
);
const emptyTitle = el("span", "empty-title");
const emptyText = el("span", "empty-text");
const empty = el("div", "empty", emptyTitle, emptyText);
const footerText = el("span", "footer-text");
const reconnect = button("reconnect", "ext-reconnect", "Reconnect");
reconnect.addEventListener("click", () => {
  if (actionPending) return;
  render({ ...state, connection: "connecting", call: null, tiles: null, tokenRejected: false });
  void act({ type: "popup.reconnect" });
});

const content = [
  el("div", "header", el("span", "mark", mark), el("span", "name", "Switchy"), status),
  callInfo,
  tiles,
  front,
  empty,
  el("div", "footer", footerText, reconnect),
  announcement,
];

function updateClock(): void {
  if (state.call?.incoming) {
    setText(clock, "Calling");
    return;
  }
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
  const { call } = next;

  statusDot.classList.toggle("connected", connected);
  setText(
    statusText,
    connected ? "Connected to Switchy" : connecting ? "Connecting" : "Switchy app not running",
  );
  callInfo.hidden = !call;
  tiles.hidden = !next.tiles;
  front.hidden = call?.tabId == null;
  empty.hidden = Boolean(next.tiles);

  if (next.tiles) renderTiles(next.tiles);
  if (call) {
    if (renderedApp !== call.app) {
      appIcon.replaceChildren(appLogo(call.app));
      renderedApp = call.app;
    }
    setText(callTitle, call.title);
    setText(appName, call.label);
    front.disabled = call.inFront;
    const label = call.inFront ? "Call tab is in front" : "Bring tab to front";
    if (frontLabel.data !== label) frontLabel.data = label;
  }
  updateClock();
  if (!next.tiles) {
    setText(emptyTitle, connecting ? "Looking for Switchy" : "Switchy isn’t open");
    setText(emptyText, connecting ? "This takes a second." : "Open it on this Mac, then reconnect.");
  }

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
  return { connection: "disconnected", port: state.port, tokenRejected: false, call: null, tiles: null };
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
