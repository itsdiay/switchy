export const MIC_SELECTORS = [
  'button[data-is-muted][aria-label*="microphone" i]',
  'button[data-is-muted][aria-label*="mic" i]',
  'div[role="button"][data-is-muted][aria-label*="microphone" i]',
  'button[jsname="BOHaEe"]',
  '[data-is-muted][aria-label*="microphone" i]',
  'button[aria-label*="Turn off microphone" i]',
  'button[aria-label*="Turn on microphone" i]',
];

export const CAMERA_SELECTORS = [
  'button[data-is-muted][aria-label*="camera" i]',
  'div[role="button"][data-is-muted][aria-label*="camera" i]',
  'button[jsname="R3bLMe"]',
  '[data-is-muted][aria-label*="camera" i]',
  'button[aria-label*="Turn off camera" i]',
  'button[aria-label*="Turn on camera" i]',
];

export const LEAVE_SELECTORS = [
  'button[aria-label="Leave call"]',
  'button[aria-label*="Leave call" i]',
  'button[aria-label*="Leave meeting" i]',
  'button[jsname="CQylAd"]',
  '[role="button"][aria-label*="Leave call" i]',
];

export const IN_CALL_SELECTORS = [
  ...LEAVE_SELECTORS,
  "button[data-is-muted]",
  "[data-meeting-title]",
  "[data-call-ended]",
];

export function queryFirst(selectors: string[], root: ParentNode = document): HTMLElement | null {
  for (const selector of selectors) {
    const match = root.querySelector(selector);
    if (match instanceof HTMLElement) return match;
  }
  return null;
}

export function readMuted(element: HTMLElement | null): boolean | null {
  if (!element) return null;
  const data = element.getAttribute("data-is-muted");
  if (data === "true") return true;
  if (data === "false") return false;
  const label = `${element.getAttribute("aria-label") ?? ""} ${element.getAttribute("data-tooltip") ?? ""}`.toLowerCase();
  if (label.includes("turn on microphone") || label.includes("unmute")) return true;
  if (label.includes("turn off microphone") || label.includes("mute microphone")) return false;
  if (label.includes("turn on camera")) return true;
  if (label.includes("turn off camera")) return false;
  return null;
}

export function isInCall(root: ParentNode = document): boolean {
  if (queryFirst(LEAVE_SELECTORS, root)) return true;
  const mic = queryFirst(MIC_SELECTORS, root);
  const camera = queryFirst(CAMERA_SELECTORS, root);
  return Boolean(mic && camera);
}
