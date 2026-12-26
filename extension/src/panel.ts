import css from "../popup.css";
import { startPopup } from "./popup";

// Injected each time the toolbar icon is clicked. Drawing the panel in the page avoids the
// window frame Dia puts around extension popups, and lets the glass blur the page behind it.
const TAG = "switchy-panel";
const world = globalThis as typeof globalThis & { switchyClosePanel?: () => void };

function openPanel(): void {
  // A panel from before an extension reload can no longer close itself.
  document.querySelectorAll(TAG).forEach((node) => node.remove());

  const host = document.createElement(TAG);
  const shadow = host.attachShadow({ mode: "closed" });
  const sheet = new CSSStyleSheet();
  sheet.replaceSync(css);
  shadow.adoptedStyleSheets = [sheet];

  const panel = document.createElement("main");
  panel.className = "popup";
  panel.tabIndex = -1;
  panel.setAttribute("role", "dialog");
  panel.setAttribute("aria-label", "Switchy");
  shadow.append(panel);

  const previousFocus = document.activeElement;
  const listeners = new AbortController();
  const { signal } = listeners;
  const close = () => {
    listeners.abort();
    stop();
    const hadFocus = document.activeElement === host;
    host.remove();
    delete world.switchyClosePanel;
    if (hadFocus && previousFocus instanceof HTMLElement) previousFocus.focus({ preventScroll: true });
  };
  const stop = startPopup(panel, { onFront: close });
  world.switchyClosePanel = close;

  window.addEventListener(
    "keydown",
    (event) => {
      if (event.key !== "Escape") return;
      event.preventDefault();
      event.stopImmediatePropagation();
      close();
    },
    { capture: true, signal },
  );
  window.addEventListener(
    "pointerdown",
    (event) => {
      if (!event.composedPath().includes(host)) close();
    },
    { capture: true, signal },
  );
  // Clicks in an iframe only show up here as a loss of focus to that iframe.
  window.addEventListener(
    "blur",
    () => {
      if (document.activeElement instanceof HTMLIFrameElement) close();
    },
    { signal },
  );
  document.addEventListener(
    "visibilitychange",
    () => {
      if (document.hidden) close();
    },
    { signal },
  );
  window.addEventListener("pagehide", close, { signal });
  // Keys typed in the panel must not trigger the page's shortcuts.
  for (const type of ["keydown", "keyup", "keypress"]) {
    host.addEventListener(type, (event) => event.stopPropagation());
  }

  document.documentElement.append(host);
  // The top layer keeps the panel above everything in the page.
  host.popover = "manual";
  host.showPopover();
  panel.focus({ preventScroll: true });
}

if (world.switchyClosePanel) world.switchyClosePanel();
else openPanel();
