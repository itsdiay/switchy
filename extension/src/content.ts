import type { WebCallApp } from "@switchy/protocol";
import { adapterForUrl, adapterInCall, adapterInLobby, adapterTitle, readAdapterMuted, selectorsFor } from "./adapters";
import { queryFirst } from "./selectors";

type CallCommand = "toggleMic" | "muteMic" | "toggleCamera" | "turnCameraOff" | "leaveCall";

interface CallDomState {
  app: WebCallApp;
  inCall: boolean;
  lobby: boolean;
  micMuted: boolean;
  cameraOff: boolean;
  title: string;
  url: string;
}

function currentApp(): WebCallApp | null {
  return adapterForUrl(location.href);
}

function readState(): CallDomState | null {
  const app = currentApp();
  if (!app) return null;
  const selectors = selectorsFor(app);
  const mic = queryFirst(selectors.mic);
  const camera = queryFirst(selectors.camera);
  const micMuted = readAdapterMuted(mic);
  const cameraOff = readAdapterMuted(camera);
  return {
    app,
    inCall: adapterInCall(app),
    lobby: adapterInLobby(app),
    micMuted: micMuted ?? false,
    cameraOff: cameraOff ?? false,
    title: adapterTitle(app, document.title),
    url: location.href,
  };
}

function click(element: HTMLElement | null): boolean {
  if (!element) return false;
  element.click();
  return true;
}

function runCommand(command: CallCommand): boolean {
  const app = currentApp();
  if (!app) return false;
  const selectors = selectorsFor(app);
  if (command === "toggleMic") return click(queryFirst(selectors.mic));
  if (command === "toggleCamera") return click(queryFirst(selectors.camera));
  if (command === "muteMic") {
    // Only press the button when it clearly says the mic is on.
    const mic = queryFirst(selectors.mic);
    return readAdapterMuted(mic) === false && click(mic);
  }
  if (command === "turnCameraOff") {
    // Only press the button when it clearly says the camera is on.
    const camera = queryFirst(selectors.camera);
    return readAdapterMuted(camera) === false && click(camera);
  }
  if (command === "leaveCall") return click(queryFirst(selectors.leave));
  return false;
}

let lastPayload = "";

function publish(): void {
  const state = readState();
  if (!state) return;
  const payload = JSON.stringify(state);
  if (payload === lastPayload) return;
  lastPayload = payload;
  void chrome.runtime.sendMessage({ type: "meet.dom", state });
}

const observer = new MutationObserver(() => publish());
observer.observe(document.documentElement, {
  subtree: true,
  childList: true,
  attributes: true,
  attributeFilter: ["data-is-muted", "aria-label", "aria-pressed", "data-tid", "title"],
});

setInterval(publish, 1000);
publish();

chrome.runtime.onMessage.addListener((message, _sender, sendResponse) => {
  if (message?.type === "meet.command") {
    const ok = runCommand(message.command as CallCommand);
    setTimeout(publish, 150);
    sendResponse({ ok });
    return true;
  }
  if (message?.type === "meet.query") {
    sendResponse(readState());
    return true;
  }
  return false;
});
