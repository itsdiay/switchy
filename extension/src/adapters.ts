import type { WebCallApp } from "@switchy/protocol";
import {
  CAMERA_SELECTORS as MEET_CAMERA_SELECTORS,
  LEAVE_SELECTORS as MEET_LEAVE_SELECTORS,
  MIC_SELECTORS as MEET_MIC_SELECTORS,
  hasJoinButton,
  isInCall as meetIsInCall,
  isMeetPrejoin,
  queryFirst,
  readMuted,
} from "./selectors";
import { matchWebAdapter, webAppTitle } from "./hosts";

export interface AdapterSelectors {
  mic: string[];
  camera: string[];
  leave: string[];
}

const ZOOM_MIC_SELECTORS = [
  'button[aria-label*="mute my microphone" i]',
  'button[aria-label*="unmute my microphone" i]',
  'button[aria-label*="mute microphone" i]',
  'button[aria-label*="unmute microphone" i]',
  'button[aria-label="Mute"]',
  'button[aria-label="Unmute"]',
  'button[aria-label*="Mute" i]',
  'button[aria-label*="Unmute" i]',
  '[role="button"][aria-label*="mute" i]',
];

const ZOOM_CAMERA_SELECTORS = [
  'button[aria-label*="start video" i]',
  'button[aria-label*="stop video" i]',
  'button[aria-label*="start my video" i]',
  'button[aria-label*="stop my video" i]',
  'button[aria-label*="camera" i]',
  '[role="button"][aria-label*="video" i]',
];

const ZOOM_LEAVE_SELECTORS = [
  'button[aria-label*="leave" i]',
  'button[aria-label*="end meeting" i]',
  'button[aria-label*="end call" i]',
  '[role="button"][aria-label*="leave" i]',
];

const TEAMS_MIC_SELECTORS = [
  'button[data-tid="toggle-mute"]',
  'button[aria-label*="mute" i]',
  'button[aria-label*="unmute" i]',
  'button[aria-label*="microphone" i]',
  '[role="button"][aria-label*="mute" i]',
];

const TEAMS_CAMERA_SELECTORS = [
  'button[data-tid="toggle-video"]',
  'button[aria-label*="camera" i]',
  'button[aria-label*="video" i]',
  '[role="button"][aria-label*="camera" i]',
];

const TEAMS_LEAVE_SELECTORS = [
  'button[data-tid="hangup-button"]',
  'button[data-tid="hangup-main-btn"]',
  'button[aria-label*="leave" i]',
  'button[aria-label*="hang up" i]',
  'button[aria-label*="hangup" i]',
  '[role="button"][aria-label*="leave" i]',
];

export const ADAPTER_SELECTORS: Record<WebCallApp, AdapterSelectors> = {
  meet: {
    mic: MEET_MIC_SELECTORS,
    camera: MEET_CAMERA_SELECTORS,
    leave: MEET_LEAVE_SELECTORS,
  },
  zoom: {
    mic: ZOOM_MIC_SELECTORS,
    camera: ZOOM_CAMERA_SELECTORS,
    leave: ZOOM_LEAVE_SELECTORS,
  },
  teams: {
    mic: TEAMS_MIC_SELECTORS,
    camera: TEAMS_CAMERA_SELECTORS,
    leave: TEAMS_LEAVE_SELECTORS,
  },
};

export function adapterForUrl(url: string): WebCallApp | null {
  return matchWebAdapter(url);
}

export function selectorsFor(app: WebCallApp): AdapterSelectors {
  return ADAPTER_SELECTORS[app];
}

export function readAdapterMuted(element: HTMLElement | null): boolean | null {
  const base = readMuted(element);
  if (base !== null) return base;
  if (!element) return null;
  const label = `${element.getAttribute("aria-label") ?? ""} ${element.getAttribute("data-tid") ?? ""} ${element.getAttribute("title") ?? ""}`.toLowerCase();
  if (label.includes("unmute") || label.includes("start video") || label.includes("start my video")) return true;
  if (label.includes("turn camera on") || label.includes("camera off") || label.includes("video off")) return true;
  if (/\bmute\b/.test(label) || label.includes("stop video") || label.includes("stop my video")) return false;
  if (label.includes("turn camera off") || label.includes("camera on") || label.includes("video on")) return false;
  return null;
}

export function adapterInCall(app: WebCallApp, root: ParentNode = document): boolean {
  if (app === "meet") return meetIsInCall(root);
  const selectors = selectorsFor(app);
  if (queryFirst(selectors.leave, root)) return true;
  if (hasJoinButton(root)) return false;
  const mic = queryFirst(selectors.mic, root);
  const camera = queryFirst(selectors.camera, root);
  return Boolean(mic && camera);
}

/** The screen before joining, or waiting to be let in. */
export function adapterInLobby(app: WebCallApp, root: ParentNode = document): boolean {
  if (app === "meet") return isMeetPrejoin(root);
  if (adapterInCall(app, root) || !hasJoinButton(root)) return false;
  const selectors = selectorsFor(app);
  return Boolean(queryFirst(selectors.mic, root) || queryFirst(selectors.camera, root));
}

export function adapterTitle(app: WebCallApp, documentTitle: string): string {
  return documentTitle || webAppTitle(app);
}
