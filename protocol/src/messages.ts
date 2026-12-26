import { PROTOCOL_VERSION } from "./constants";
import {
  isNativeCallApp,
  isWebCallApp,
  type AggregatedState,
  type CalendarEventRow,
  type CalendarFeed,
  type ClientRole,
  type CommandName,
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
}

export interface NativeStateMessage {
  v: typeof PROTOCOL_VERSION;
  type: "native.state";
  state: NativeCallState;
}

export interface CalendarStateMessage {
  v: typeof PROTOCOL_VERSION;
  type: "calendar.state";
  state: CalendarFeed;
}

export interface CommandMessage {
  v: typeof PROTOCOL_VERSION;
  type: "command";
  command: CommandName;
  settings?: Partial<Settings>;
  previewScene?: PreviewScene;
}

export interface MeetCommandMessage {
  v: typeof PROTOCOL_VERSION;
  type: "meet.command";
  command: MeetCommandName;
  app?: WebCallApp;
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
  | CalendarStateMessage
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
];
const MEET_COMMANDS: MeetCommandName[] = ["toggleMic", "toggleCamera", "turnCameraOff", "leaveCall"];
const NATIVE_COMMANDS: NativeCommandName[] = [
  "toggleMic",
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
    typeof value.micMuted === "boolean" &&
    typeof value.cameraOff === "boolean" &&
    isFiniteNumber(value.updatedAt)
  );
}

export function isNativeCallState(value: unknown): value is NativeCallState {
  if (!isRecord(value)) return false;
  if (typeof value.accessibilityTrusted !== "boolean") return false;
  if (!isFiniteNumber(value.updatedAt)) return false;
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

function isCalendarEventRow(value: unknown): value is CalendarEventRow {
  if (!isRecord(value)) return false;
  const row = value;
  return (
    isFiniteNumber(row.startMs) &&
    isFiniteNumber(row.endMs) &&
    [row.allDay, row.cancelled, row.declined].every((flag) => typeof flag === "boolean") &&
    [row.id, row.title, row.calendar, row.location, row.notes, row.url, row.conferenceUrl].every(
      (text) => typeof text === "string",
    )
  );
}

export function isCalendarFeed(value: unknown): value is CalendarFeed {
  if (!isRecord(value) || typeof value.allowed !== "boolean") return false;
  return Array.isArray(value.events) && value.events.every(isCalendarEventRow);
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
    case "calendar.state": {
      if (!isCalendarFeed(parsed.state)) {
        throw new Error("calendar.state payload is invalid");
      }
      return {
        v: PROTOCOL_VERSION,
        type: "calendar.state",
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

export function meetStateMessage(state: MeetCallState | null): MeetStateMessage {
  return { v: PROTOCOL_VERSION, type: "meet.state", state };
}

export function commandMessage(
  command: CommandName,
  extras?: { settings?: Partial<Settings>; previewScene?: PreviewScene },
): CommandMessage {
  return { v: PROTOCOL_VERSION, type: "command", command, ...extras };
}
