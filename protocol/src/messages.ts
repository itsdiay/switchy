import { PROTOCOL_VERSION } from "./constants";
import {
  isNativeCallApp,
  isWebCallApp,
  type AggregatedState,
  type ClientRole,
  type CommandName,
  type DetectedTab,
  type MeetCallState,
  type MeetCommandName,
  type NativeCallState,
  type NativeCommandName,
  type PreviewScene,
  type Settings,
  type WebCallApp,
} from "./types";

export interface HelloMessage {
  v: typeof PROTOCOL_VERSION;
  type: "hello";
  role: ClientRole;
  token: string;
  clientId?: string;
}

export interface MeetStateMessage {
  v: typeof PROTOCOL_VERSION;
  type: "meet.state";
  state: MeetCallState | null;
  tabs?: DetectedTab[];
}

export interface NativeStateMessage {
  v: typeof PROTOCOL_VERSION;
  type: "native.state";
  state: NativeCallState;
}

export interface CommandMessage {
  v: typeof PROTOCOL_VERSION;
  type: "command";
  command: CommandName;
  settings?: Partial<Settings>;
  previewScene?: PreviewScene;
  tabId?: number;
}

export interface MeetCommandMessage {
  v: typeof PROTOCOL_VERSION;
  type: "meet.command";
  command: MeetCommandName;
  app?: WebCallApp;
  tabId?: number;
}

export interface NativeCommandMessage {
  v: typeof PROTOCOL_VERSION;
  type: "native.command";
  command: NativeCommandName;
}

export interface SnapshotMessage {
  v: typeof PROTOCOL_VERSION;
  type: "snapshot";
  snapshot: AggregatedState;
}

export interface AckMessage {
  v: typeof PROTOCOL_VERSION;
  type: "ack";
  ok: boolean;
  error?: string;
}

export interface ErrorMessage {
  v: typeof PROTOCOL_VERSION;
  type: "error";
  error: string;
}

export type ClientMessage =
  | HelloMessage
  | MeetStateMessage
  | NativeStateMessage
  | CommandMessage;

export type ServerMessage =
  | SnapshotMessage
  | MeetCommandMessage
  | NativeCommandMessage
  | AckMessage
  | ErrorMessage;

export type ProtocolMessage = ClientMessage | ServerMessage;

const CLIENT_ROLES: ClientRole[] = ["extension", "plugin", "menubar", "watcher", "cli"];
const COMMANDS: CommandName[] = [
  "toggleMic",
  "toggleCamera",
  "smartCall",
  "joinMeeting",
  "leaveCall",
  "answerCall",
  "updateSettings",
  "setPreview",
  "focusTab",
];
const MEET_COMMANDS: MeetCommandName[] = [
  "toggleMic",
  "muteMic",
  "unmuteMic",
  "toggleCamera",
  "turnCameraOff",
  "turnCameraOn",
  "join",
  "leaveCall",
  "focusTab",
];
const NATIVE_COMMANDS: NativeCommandName[] = [
  "toggleMic",
  "muteMic",
  "toggleCamera",
  "turnCameraOff",
  "leaveCall",
  "answerCall",
];

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function isFiniteNumber(value: unknown): value is number {
  return typeof value === "number" && Number.isFinite(value);
}

export function isMeetCallState(value: unknown): value is MeetCallState {
  if (!isRecord(value)) return false;
  if (value.app !== undefined && !isWebCallApp(value.app)) return false;
  return (
    isFiniteNumber(value.tabId) &&
    typeof value.url === "string" &&
    typeof value.title === "string" &&
    typeof value.inCall === "boolean" &&
    (value.lobby === undefined || typeof value.lobby === "boolean") &&
    typeof value.micMuted === "boolean" &&
    typeof value.cameraOff === "boolean" &&
    isFiniteNumber(value.updatedAt)
  );
}

export function isDetectedTab(value: unknown): value is DetectedTab {
  return (
    isRecord(value) &&
    isFiniteNumber(value.tabId) &&
    isWebCallApp(value.app) &&
    typeof value.title === "string" &&
    (value.status === "idle" || value.status === "lobby" || value.status === "in-call")
  );
}

export function isNativeCallState(value: unknown): value is NativeCallState {
  if (!isRecord(value)) return false;
  if (typeof value.accessibilityTrusted !== "boolean") return false;
  if (!isFiniteNumber(value.updatedAt)) return false;
  if (value.running !== undefined && !(Array.isArray(value.running) && value.running.every(isNativeCallApp))) return false;
  if (value.incoming !== null) {
    if (!isRecord(value.incoming)) return false;
    if (!isNativeCallApp(value.incoming.app)) return false;
    if (typeof value.incoming.label !== "string") return false;
    if (value.incoming.via !== undefined && value.incoming.via !== "iphone") return false;
    if (value.incoming.caller !== undefined && typeof value.incoming.caller !== "string") return false;
  }
  if (value.active !== null) {
    if (!isRecord(value.active)) return false;
    if (!isNativeCallApp(value.active.app)) return false;
    if (typeof value.active.micMuted !== "boolean") return false;
    if (typeof value.active.cameraOff !== "boolean") return false;
    if (!isFiniteNumber(value.active.startedAt)) return false;
    if (typeof value.active.label !== "string") return false;
    if (value.active.via !== undefined && value.active.via !== "iphone") return false;
    if (value.active.caller !== undefined && typeof value.active.caller !== "string") return false;
  }
  return true;
}

export function parseMessage(raw: string): ProtocolMessage {
  let parsed: unknown;
  try {
    parsed = JSON.parse(raw);
  } catch {
    throw new Error("Message is not valid JSON");
  }
  if (!isRecord(parsed)) {
    throw new Error("Message must be a JSON object");
  }
  if (parsed.v !== PROTOCOL_VERSION) {
    throw new Error(`Unsupported protocol version: ${String(parsed.v)}`);
  }
  if (typeof parsed.type !== "string") {
    throw new Error("Message type is required");
  }

  switch (parsed.type) {
    case "hello": {
      if (!CLIENT_ROLES.includes(parsed.role as ClientRole)) {
        throw new Error("hello.role is invalid");
      }
      if (typeof parsed.token !== "string" || parsed.token.length === 0) {
        throw new Error("hello.token is required");
      }
      return {
        v: PROTOCOL_VERSION,
        type: "hello",
        role: parsed.role as ClientRole,
        token: parsed.token,
        clientId: typeof parsed.clientId === "string" ? parsed.clientId : undefined,
      };
    }
    case "meet.state":
    case "web.state": {
      if (parsed.state !== null && !isMeetCallState(parsed.state)) {
        throw new Error("meet.state payload is invalid");
      }
      return {
        v: PROTOCOL_VERSION,
        type: "meet.state",
        state: parsed.state as MeetCallState | null,
        tabs: Array.isArray(parsed.tabs) ? parsed.tabs.filter(isDetectedTab) : undefined,
      };
    }
    case "native.state": {
      if (!isNativeCallState(parsed.state)) {
        throw new Error("native.state payload is invalid");
      }
      return {
        v: PROTOCOL_VERSION,
        type: "native.state",
        state: parsed.state,
      };
    }
    case "command": {
      if (!COMMANDS.includes(parsed.command as CommandName)) {
        throw new Error("command is invalid");
      }
      return {
        v: PROTOCOL_VERSION,
        type: "command",
        command: parsed.command as CommandName,
        settings: isRecord(parsed.settings) ? (parsed.settings as Partial<Settings>) : undefined,
        previewScene: typeof parsed.previewScene === "string" ? (parsed.previewScene as PreviewScene) : undefined,
        tabId: isFiniteNumber(parsed.tabId) ? parsed.tabId : undefined,
      };
    }
    case "meet.command":
    case "web.command": {
      if (!MEET_COMMANDS.includes(parsed.command as MeetCommandName)) {
        throw new Error("meet.command is invalid");
      }
      if (parsed.app !== undefined && !isWebCallApp(parsed.app)) {
        throw new Error("meet.command app is invalid");
      }
      return {
        v: PROTOCOL_VERSION,
        type: "meet.command",
        command: parsed.command as MeetCommandName,
        app: isWebCallApp(parsed.app) ? parsed.app : undefined,
        tabId: isFiniteNumber(parsed.tabId) ? parsed.tabId : undefined,
      };
    }
    case "native.command": {
      if (!NATIVE_COMMANDS.includes(parsed.command as NativeCommandName)) {
        throw new Error("native.command is invalid");
      }
      return {
        v: PROTOCOL_VERSION,
        type: "native.command",
        command: parsed.command as NativeCommandName,
      };
    }
    case "snapshot": {
      if (!isRecord(parsed.snapshot)) {
        throw new Error("snapshot payload is invalid");
      }
      return {
        v: PROTOCOL_VERSION,
        type: "snapshot",
        snapshot: parsed.snapshot as unknown as AggregatedState,
      };
    }
    case "ack": {
      if (typeof parsed.ok !== "boolean") {
        throw new Error("ack.ok is required");
      }
      return {
        v: PROTOCOL_VERSION,
        type: "ack",
        ok: parsed.ok,
        error: typeof parsed.error === "string" ? parsed.error : undefined,
      };
    }
    case "error": {
      if (typeof parsed.error !== "string") {
        throw new Error("error message is required");
      }
      return {
        v: PROTOCOL_VERSION,
        type: "error",
        error: parsed.error,
      };
    }
    default:
      throw new Error(`Unknown message type: ${parsed.type}`);
  }
}

export function encodeMessage(message: ProtocolMessage): string {
  return JSON.stringify(message);
}

export function helloMessage(role: ClientRole, token: string, clientId?: string): HelloMessage {
  return { v: PROTOCOL_VERSION, type: "hello", role, token, clientId };
}

export function meetStateMessage(state: MeetCallState | null, tabs?: DetectedTab[]): MeetStateMessage {
  return { v: PROTOCOL_VERSION, type: "meet.state", state, tabs };
}

export function commandMessage(
  command: CommandName,
  extras?: { settings?: Partial<Settings>; previewScene?: PreviewScene; tabId?: number },
): CommandMessage {
  return { v: PROTOCOL_VERSION, type: "command", command, ...extras };
}
