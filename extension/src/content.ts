import type { WebCallApp } from "@switchy/protocol";
import { adapterForUrl, adapterInCall, adapterInLobby, adapterTitle, readAdapterMuted, selectorsFor } from "./adapters";
import { queryFirst, queryJoinButton } from "./selectors";

type CallCommand =
  | "toggleMic"
  | "muteMic"
  | "unmuteMic"
  | "toggleCamera"
  | "turnCameraOff"
  | "turnCameraOn"
  | "join"
  | "leaveCall";

interface CallDomState {
  app: WebCallApp;
  inCall: boolean;
  lobby: boolean;
  micMuted: boolean;
  cameraOff: boolean;
  title: string;
  url: string;
}

interface ContentRuntime {
  stop: () => void;
}

const RUNTIME_KEY = "__switchyCallContent";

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
  if (command === "unmuteMic") {
    const mic = queryFirst(selectors.mic);
    return readAdapterMuted(mic) === true && click(mic);
  }
  if (command === "turnCameraOff") {
    // Only press the button when it clearly says the camera is on.
    const camera = queryFirst(selectors.camera);
    return readAdapterMuted(camera) === false && click(camera);
  }
  if (command === "turnCameraOn") {
    const camera = queryFirst(selectors.camera);
    return readAdapterMuted(camera) === true && click(camera);
  }
  if (command === "join") return click(queryJoinButton());
  if (command === "leaveCall") return click(queryFirst(selectors.leave));
  return false;
}

/** Reloading the extension leaves this page's old content script running with a dead runtime. */
export function extensionContextValid(): boolean {
  try {
    return Boolean(chrome.runtime?.id);
  } catch {
    return false;
  }
}

function isInvalidatedContext(error: unknown): boolean {
  const message = error instanceof Error ? error.message : String(error ?? "");
  return /extension context invalidated/i.test(message) || !extensionContextValid();
}

/** Starts the call observer, replacing any earlier instance in this page. */
export function startContentScript(): void {
  const world = globalThis as typeof globalThis & { [RUNTIME_KEY]?: ContentRuntime };
  world[RUNTIME_KEY]?.stop();

  let stopped = false;
  let lastPayload = "";
  let timer: ReturnType<typeof setInterval> | undefined;
  let observer: MutationObserver | undefined;

  const runtime: ContentRuntime = {
    stop() {
      if (stopped) return;
      stopped = true;
      observer?.disconnect();
      if (timer !== undefined) clearInterval(timer);
      try {
        chrome.runtime.onMessage.removeListener(onMessage);
      } catch {
        // The runtime is already gone after an extension reload.
      }
      if (world[RUNTIME_KEY] === runtime) delete world[RUNTIME_KEY];
    },
  };

  function stopIfInvalidated(): boolean {
    if (extensionContextValid()) return false;
    runtime.stop();
    return true;
  }

  function publish(): void {
    if (stopped) return;
    if (stopIfInvalidated()) return;
    const state = readState();
    if (!state) return;
    const payload = JSON.stringify(state);
    if (payload === lastPayload) return;
    lastPayload = payload;
    try {
      const pending = chrome.runtime.sendMessage({ type: "meet.dom", state }) as Promise<unknown> | void;
      if (pending && typeof pending.then === "function") {
        void pending.catch((error: unknown) => {
          if (isInvalidatedContext(error)) runtime.stop();
        });
      }
      if (chrome.runtime.lastError && isInvalidatedContext(chrome.runtime.lastError.message)) {
        runtime.stop();
      }
    } catch (error) {
      if (isInvalidatedContext(error)) runtime.stop();
    }
  }

  observer = new MutationObserver(() => publish());
  observer.observe(document.documentElement, {
    subtree: true,
    childList: true,
    attributes: true,
    attributeFilter: ["data-is-muted", "aria-label", "aria-pressed", "data-tid", "title"],
  });

  timer = setInterval(publish, 1000);
  publish();

  function onMessage(
    message: { type?: string; command?: CallCommand },
    _sender: chrome.runtime.MessageSender,
    sendResponse: (response?: unknown) => void,
  ): boolean {
    if (stopped) return false;
    if (stopIfInvalidated()) return false;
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
  }

  try {
    chrome.runtime.onMessage.addListener(onMessage);
  } catch (error) {
    if (isInvalidatedContext(error)) runtime.stop();
  }

  if (!stopped) world[RUNTIME_KEY] = runtime;
}

startContentScript();
