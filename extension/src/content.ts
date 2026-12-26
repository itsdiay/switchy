import {
  CAMERA_SELECTORS,
  LEAVE_SELECTORS,
  MIC_SELECTORS,
  isInCall,
  queryFirst,
  readMuted,
} from "./selectors";

type MeetCommand = "toggleMic" | "toggleCamera" | "leaveCall";

interface MeetDomState {
  inCall: boolean;
  micMuted: boolean;
  cameraOff: boolean;
  title: string;
  url: string;
}

function readState(): MeetDomState {
  const mic = queryFirst(MIC_SELECTORS);
  const camera = queryFirst(CAMERA_SELECTORS);
  const micMuted = readMuted(mic);
  const cameraOff = readMuted(camera);
  return {
    inCall: isInCall(),
    micMuted: micMuted ?? false,
    cameraOff: cameraOff ?? false,
    title: document.title || "Google Meet",
    url: location.href,
  };
}

function click(element: HTMLElement | null): boolean {
  if (!element) return false;
  element.click();
  return true;
}

function runCommand(command: MeetCommand): boolean {
  if (command === "toggleMic") return click(queryFirst(MIC_SELECTORS));
  if (command === "toggleCamera") return click(queryFirst(CAMERA_SELECTORS));
  return click(queryFirst(LEAVE_SELECTORS));
}

let lastPayload = "";

function publish(): void {
  const state = readState();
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
  attributeFilter: ["data-is-muted", "aria-label", "aria-pressed"],
});

setInterval(publish, 1000);
publish();

chrome.runtime.onMessage.addListener((message, _sender, sendResponse) => {
  if (message?.type === "meet.command") {
    const ok = runCommand(message.command as MeetCommand);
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
