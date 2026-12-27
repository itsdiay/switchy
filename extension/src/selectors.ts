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
    if (match && typeof (match as HTMLElement).getAttribute === "function") return match as HTMLElement;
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

/**
 * Google Meet shows the same microphone and camera buttons on the pre-join
 * lobby and in the waiting room as it does in the call. Those screens are not
 * a call: only the Leave call button means the user has actually joined.
 */
export const MEET_PREJOIN_LABELS = [
  "join now",
  "ask to join",
  "switch here",
  "join here too",
  "other ways to join",
];

export const MEET_WAITING_ROOM_PHRASES = [
  "asking to be let in",
  "asking to join",
  "you'll join the call when someone lets you in",
  "you will join the call when someone lets you in",
  "please wait until a meeting host brings you into the call",
  "someone in the call should let you in",
  "waiting for the host",
];

function controlLabel(element: Element): string {
  return ((element.getAttribute("aria-label") ?? "") + " " + (element.textContent ?? ""))
    .replace(/[‘’]/g, "'")
    .toLowerCase();
}

export function isMeetPrejoin(root: ParentNode = document): boolean {
  const controls = root.querySelectorAll("button, [role='button']");
  for (const control of Array.from(controls)) {
    const label = controlLabel(control);
    if (MEET_PREJOIN_LABELS.some((needle) => label.includes(needle))) return true;
  }
  const scope = root as ParentNode & { body?: HTMLElement | null };
  const text = (scope.body?.textContent ?? (root as Element).textContent ?? "")
    .replace(/[‘’]/g, "'")
    .toLowerCase();
  return MEET_WAITING_ROOM_PHRASES.some((phrase) => text.includes(phrase));
}

const PREJOIN_BUTTONS = ["join", "join now", "ask to join", "join meeting"];

/** Labels that actually enter the meeting. "Other ways to join" is a menu, not a join. */
const JOIN_CLICK_LABELS = ["join now", "ask to join", "switch here", "join here too", "join meeting"];

function joinControlText(element: Element): { aria: string; text: string } {
  return {
    aria: (element.getAttribute("aria-label") ?? "").replace(/[‘’]/g, "'").replace(/\s+/g, " ").trim().toLowerCase(),
    text: (element.textContent ?? "").replace(/[‘’]/g, "'").replace(/\s+/g, " ").trim().toLowerCase(),
  };
}

function isJoinClickLabel(label: string): boolean {
  if (!label || label.includes("other ways to join")) return false;
  if (JOIN_CLICK_LABELS.some((needle) => label.includes(needle))) return true;
  return label === "join";
}

/** The lobby button that joins the meeting, including Zoom and Teams pre-join. */
export function queryJoinButton(root: ParentNode = document): HTMLElement | null {
  const controls = root.querySelectorAll("button, [role='button']");
  for (const control of Array.from(controls)) {
    const { aria, text } = joinControlText(control);
    if (isJoinClickLabel(aria) || isJoinClickLabel(text)) return control as HTMLElement;
  }
  return null;
}

/** The Zoom and Teams screens before a call also show microphone and camera buttons. */
export function hasJoinButton(root: ParentNode = document): boolean {
  return Array.from(root.querySelectorAll("button, [role='button']")).some((control) =>
    [control.getAttribute("aria-label"), control.textContent].some((label) =>
      PREJOIN_BUTTONS.includes((label ?? "").trim().toLowerCase()),
    ),
  );
}

export function isInCall(root: ParentNode = document): boolean {
  if (isMeetPrejoin(root)) return false;
  // The lobby has microphone and camera buttons but no Leave call button.
  return Boolean(queryFirst(LEAVE_SELECTORS, root));
}
