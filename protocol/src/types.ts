export type ClientRole = "extension" | "plugin" | "menubar" | "watcher" | "cli";

export const WEB_CALL_APPS = ["meet", "zoom", "teams"] as const;
export type WebCallApp = (typeof WEB_CALL_APPS)[number];

export const NATIVE_CALL_APPS = [
  "slack",
  "facetime",
  "zoom",
  "discord",
  "telegram",
  "whatsapp",
  "teams",
] as const;
export type NativeCallApp = (typeof NATIVE_CALL_APPS)[number];

export const CALL_APPS = [
  "meet",
  "slack",
  "facetime",
  "zoom",
  "discord",
  "telegram",
  "whatsapp",
  "teams",
] as const;
export type CallApp = (typeof CALL_APPS)[number];
export type CallSource = CallApp | "system" | "none";
export type SessionStatus = "idle" | "incoming" | "in-call";

export const DEFAULT_CALL_APPS = [
  "meet",
  "zoom",
  "facetime",
  "slack",
  "discord",
  "teams",
  "whatsapp",
  "telegram",
] as const;
export type DefaultCallApp = (typeof DEFAULT_CALL_APPS)[number];

export type MicKeyState = "unmuted" | "muted" | "system-muted";
export type CameraKeyState = "on" | "off" | "idle";
export type SmartCallKeyState = "join" | "start" | "answer" | "leave";

export type CommandName =
  | "toggleMic"
  | "toggleCamera"
  | "smartCall"
  | "joinMeeting"
  | "leaveCall"
  | "answerCall"
  | "updateSettings"
  | "setPreview"
  | "focusTab";

export type MeetCommandName =
  | "toggleMic"
  | "muteMic"
  | "unmuteMic"
  | "toggleCamera"
  | "turnCameraOff"
  | "turnCameraOn"
  | "join"
  | "leaveCall"
  | "focusTab";
export type NativeCommandName =
  | "toggleMic"
  | "muteMic"
  | "toggleCamera"
  | "turnCameraOff"
  | "leaveCall"
  | "answerCall";

export type MeetingProvider =
  | "meet"
  | "zoom"
  | "slack"
  | "teams"
  | "webex"
  | "whereby"
  | "jitsi"
  | "facetime"
  | "unknown";

export type PreviewScene =
  | "idle"
  | "start"
  | "idle-system-muted"
  | "meet-live"
  | "meet-muted"
  | "incoming-facetime"
  | "incoming-slack"
  | "incoming-zoom"
  | "incoming-meet"
  | "incoming-teams"
  | "incoming-discord"
  | "incoming-telegram"
  | "incoming-whatsapp"
  | "incoming-iphone"
  | "facetime-live"
  | "slack-live"
  | "zoom-live"
  | "discord-live"
  | "teams-live";

export interface MeetCallState {
  app?: WebCallApp;
  tabId: number;
  url: string;
  title: string;
  inCall: boolean;
  /** Pre-join or waiting-room screen. Mic, camera, and join stay controllable while this is set. */
  lobby?: boolean;
  micMuted: boolean;
  cameraOff: boolean;
  updatedAt: number;
}

export type WebCallState = MeetCallState;

/** One open tab of a call app, whether or not a call is on in it. */
export interface DetectedTab {
  tabId: number;
  app: WebCallApp;
  title: string;
  status: "idle" | "lobby" | "in-call";
}

/** One running desktop app that can hold a call. */
export interface DetectedApp {
  app: NativeCallApp;
  status: SessionStatus;
}

export interface NativeIncoming {
  app: NativeCallApp;
  label: string;
  via?: "iphone";
  caller?: string;
}

export interface NativeActiveCall {
  app: NativeCallApp;
  via?: "iphone";
  caller?: string;
  micMuted: boolean;
  cameraOff: boolean;
  startedAt: number;
  label: string;
}

export interface NativeCallState {
  accessibilityTrusted: boolean;
  incoming: NativeIncoming | null;
  active: NativeActiveCall | null;
  /** Supported apps that are open. Older helpers do not send it. */
  running?: NativeCallApp[];
  updatedAt: number;
}

export interface SystemMicState {
  muted: boolean;
  method: "mute" | "volume" | "unavailable";
  available: boolean;
}

export interface MeetingCandidate {
  id: string;
  title: string;
  startMs: number;
  endMs: number;
  calendar: string;
  url: string;
  provider: MeetingProvider;
}

export interface SourceToggles {
  meet: boolean;
  slack: boolean;
  facetime: boolean;
  zoom: boolean;
  discord: boolean;
  telegram: boolean;
  whatsapp: boolean;
  teams: boolean;
  systemMic: boolean;
  calendar: boolean;
}

export interface Settings {
  sources: SourceToggles;
  calendarLookaheadMinutes: number;
  browserApp: string;
  defaultCallApp: DefaultCallApp;
  previewKeyStates: boolean;
  previewScene: PreviewScene;
  /** Mic key choice between calls: whether to mute the mic when the next call starts. */
  preferredStartMuted: boolean;
  /** Camera key choice between calls: whether to turn the camera off when the next call starts. */
  preferredStartCameraOff: boolean;
  /** Whether the Mac app shows a banner when a call starts. */
  callStartBanner: boolean;
}

export interface HealthState {
  daemon: boolean;
  plugin: boolean;
  extension: boolean;
  accessibility: boolean;
  calendar: boolean;
  watcher: boolean;
}

export interface AggregatedState {
  status: SessionStatus;
  source: CallSource;
  appLabel: string;
  durationMs: number | null;
  startedAt: number | null;
  incoming: (Omit<NativeIncoming, "app"> & { app: CallApp }) | null;
  via?: "iphone" | null;
  callLocation?: "web" | "desktop" | null;
  callTitle?: string | null;
  callEndsAt?: number | null;
  micMuted: boolean;
  cameraOff: boolean;
  cameraAvailable: boolean;
  micMode: "call" | "system" | "start";
  smartCall: SmartCallKeyState;
  keys: {
    mic: MicKeyState;
    camera: CameraKeyState;
    smartCall: SmartCallKeyState;
  };
  health: HealthState;
  settings: Settings;
  nextMeeting: MeetingCandidate | null;
  detected: { apps: DetectedApp[]; tabs: DetectedTab[] };
  preview: boolean;
  updatedAt: number;
}

export const DEFAULT_SETTINGS: Settings = {
  sources: {
    meet: true,
    slack: true,
    facetime: true,
    zoom: true,
    discord: true,
    telegram: true,
    whatsapp: true,
    teams: true,
    systemMic: true,
    calendar: true,
  },
  calendarLookaheadMinutes: 15,
  browserApp: "Dia",
  defaultCallApp: "meet",
  previewKeyStates: false,
  previewScene: "idle",
  preferredStartMuted: false,
  preferredStartCameraOff: false,
  callStartBanner: true,
};

export const PREVIEW_SCENES: PreviewScene[] = [
  "idle",
  "start",
  "idle-system-muted",
  "meet-live",
  "meet-muted",
  "incoming-facetime",
  "incoming-slack",
  "incoming-zoom",
  "incoming-meet",
  "incoming-teams",
  "incoming-discord",
  "incoming-telegram",
  "incoming-whatsapp",
  "incoming-iphone",
  "facetime-live",
  "slack-live",
  "zoom-live",
  "discord-live",
  "teams-live",
];

export const APP_LABELS: Record<CallApp | "system" | "none", string> = {
  meet: "Google Meet",
  slack: "Slack",
  facetime: "FaceTime",
  zoom: "Zoom",
  discord: "Discord",
  telegram: "Telegram",
  whatsapp: "WhatsApp",
  teams: "Microsoft Teams",
  system: "System Mic",
  none: "Switchy",
};

export function isWebCallApp(value: unknown): value is WebCallApp {
  return typeof value === "string" && (WEB_CALL_APPS as readonly string[]).includes(value);
}

export function isNativeCallApp(value: unknown): value is NativeCallApp {
  return typeof value === "string" && (NATIVE_CALL_APPS as readonly string[]).includes(value);
}

export function isCallApp(value: unknown): value is CallApp {
  return typeof value === "string" && (CALL_APPS as readonly string[]).includes(value);
}

export function isDefaultCallApp(value: unknown): value is DefaultCallApp {
  return typeof value === "string" && (DEFAULT_CALL_APPS as readonly string[]).includes(value);
}

export function webCallApp(state: MeetCallState | null | undefined): WebCallApp {
  return state?.app && isWebCallApp(state.app) ? state.app : "meet";
}

export function appLabel(source: CallSource): string {
  return APP_LABELS[source] ?? "Switchy";
}
