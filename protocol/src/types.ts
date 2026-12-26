export type ClientRole = "extension" | "plugin" | "menubar" | "watcher" | "cli";

export type CallApp = "meet" | "slack" | "facetime";
export type CallSource = CallApp | "system" | "none";
export type SessionStatus = "idle" | "incoming" | "in-call";

export type MicKeyState = "unmuted" | "muted" | "system-muted";
export type CameraKeyState = "on" | "off" | "idle";
export type SmartCallKeyState = "join" | "answer" | "leave";

export type CommandName =
  | "toggleMic"
  | "toggleCamera"
  | "smartCall"
  | "joinMeeting"
  | "leaveCall"
  | "answerCall"
  | "updateSettings"
  | "setPreview";

export type MeetCommandName = "toggleMic" | "toggleCamera" | "leaveCall";
export type NativeCommandName = "toggleMic" | "toggleCamera" | "leaveCall" | "answerCall";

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
  | "idle-system-muted"
  | "meet-live"
  | "meet-muted"
  | "incoming-facetime"
  | "incoming-slack"
  | "facetime-live"
  | "slack-live";

export interface MeetCallState {
  tabId: number;
  url: string;
  title: string;
  inCall: boolean;
  micMuted: boolean;
  cameraOff: boolean;
  updatedAt: number;
}

export interface NativeIncoming {
  app: "slack" | "facetime";
  label: string;
}

export interface NativeActiveCall {
  app: "slack" | "facetime";
  micMuted: boolean;
  cameraOff: boolean;
  startedAt: number;
  label: string;
}

export interface NativeCallState {
  accessibilityTrusted: boolean;
  incoming: NativeIncoming | null;
  active: NativeActiveCall | null;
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
  systemMic: boolean;
  calendar: boolean;
}

export interface Settings {
  sources: SourceToggles;
  calendarLookaheadMinutes: number;
  browserApp: string;
  previewKeyStates: boolean;
  previewScene: PreviewScene;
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
  incoming: NativeIncoming | null;
  micMuted: boolean;
  cameraOff: boolean;
  cameraAvailable: boolean;
  micMode: "call" | "system";
  smartCall: SmartCallKeyState;
  keys: {
    mic: MicKeyState;
    camera: CameraKeyState;
    smartCall: SmartCallKeyState;
  };
  health: HealthState;
  settings: Settings;
  nextMeeting: MeetingCandidate | null;
  preview: boolean;
  updatedAt: number;
}

export const DEFAULT_SETTINGS: Settings = {
  sources: {
    meet: true,
    slack: true,
    facetime: true,
    systemMic: true,
    calendar: true,
  },
  calendarLookaheadMinutes: 15,
  browserApp: "Dia",
  previewKeyStates: false,
  previewScene: "idle",
};

export const PREVIEW_SCENES: PreviewScene[] = [
  "idle",
  "idle-system-muted",
  "meet-live",
  "meet-muted",
  "incoming-facetime",
  "incoming-slack",
  "facetime-live",
  "slack-live",
];
