import type {
  AggregatedState,
  CallSource,
  HealthState,
  MeetCallState,
  MeetingCandidate,
  NativeCallState,
  PreviewScene,
  Settings,
  SystemMicState,
} from "@calldeck/protocol";
import { DEFAULT_SETTINGS } from "@calldeck/protocol";

export interface AggregatorInput {
  meet: MeetCallState | null;
  native: NativeCallState | null;
  systemMic: SystemMicState;
  settings: Settings;
  health: HealthState;
  nextMeeting: MeetingCandidate | null;
  now: number;
  callStartedAt: number | null;
}

function appLabel(source: CallSource): string {
  switch (source) {
    case "meet":
      return "Google Meet";
    case "slack":
      return "Slack";
    case "facetime":
      return "FaceTime";
    case "system":
      return "System Mic";
    default:
      return "CallDeck";
  }
}

function previewSnapshot(scene: PreviewScene, base: AggregatorInput): AggregatedState {
  const now = base.now;
  const common = {
    health: base.health,
    settings: base.settings,
    nextMeeting: base.nextMeeting,
    preview: true,
    updatedAt: now,
  };

  switch (scene) {
    case "idle-system-muted":
      return {
        ...common,
        status: "idle",
        source: "system",
        appLabel: "System Mic",
        durationMs: null,
        startedAt: null,
        incoming: null,
        micMuted: true,
        cameraOff: true,
        cameraAvailable: false,
        micMode: "system",
        smartCall: "join",
        keys: { mic: "system-muted", camera: "idle", smartCall: "join" },
      };
    case "meet-live":
      return {
        ...common,
        status: "in-call",
        source: "meet",
        appLabel: "Google Meet",
        durationMs: 12 * 60_000,
        startedAt: now - 12 * 60_000,
        incoming: null,
        micMuted: false,
        cameraOff: false,
        cameraAvailable: true,
        micMode: "call",
        smartCall: "leave",
        keys: { mic: "unmuted", camera: "on", smartCall: "leave" },
      };
    case "meet-muted":
      return {
        ...common,
        status: "in-call",
        source: "meet",
        appLabel: "Google Meet",
        durationMs: 4 * 60_000,
        startedAt: now - 4 * 60_000,
        incoming: null,
        micMuted: true,
        cameraOff: true,
        cameraAvailable: true,
        micMode: "call",
        smartCall: "leave",
        keys: { mic: "muted", camera: "off", smartCall: "leave" },
      };
    case "incoming-facetime":
      return {
        ...common,
        status: "incoming",
        source: "facetime",
        appLabel: "FaceTime",
        durationMs: null,
        startedAt: null,
        incoming: { app: "facetime", label: "FaceTime" },
        micMuted: base.systemMic.muted,
        cameraOff: true,
        cameraAvailable: false,
        micMode: "system",
        smartCall: "answer",
        keys: {
          mic: base.systemMic.muted ? "system-muted" : "unmuted",
          camera: "idle",
          smartCall: "answer",
        },
      };
    case "incoming-slack":
      return {
        ...common,
        status: "incoming",
        source: "slack",
        appLabel: "Slack",
        durationMs: null,
        startedAt: null,
        incoming: { app: "slack", label: "Slack huddle" },
        micMuted: base.systemMic.muted,
        cameraOff: true,
        cameraAvailable: false,
        micMode: "system",
        smartCall: "answer",
        keys: {
          mic: base.systemMic.muted ? "system-muted" : "unmuted",
          camera: "idle",
          smartCall: "answer",
        },
      };
    case "facetime-live":
      return {
        ...common,
        status: "in-call",
        source: "facetime",
        appLabel: "FaceTime",
        durationMs: 90_000,
        startedAt: now - 90_000,
        incoming: null,
        micMuted: false,
        cameraOff: false,
        cameraAvailable: true,
        micMode: "call",
        smartCall: "leave",
        keys: { mic: "unmuted", camera: "on", smartCall: "leave" },
      };
    case "slack-live":
      return {
        ...common,
        status: "in-call",
        source: "slack",
        appLabel: "Slack",
        durationMs: 8 * 60_000,
        startedAt: now - 8 * 60_000,
        incoming: null,
        micMuted: true,
        cameraOff: false,
        cameraAvailable: true,
        micMode: "call",
        smartCall: "leave",
        keys: { mic: "muted", camera: "on", smartCall: "leave" },
      };
    case "idle":
    default:
      return {
        ...common,
        status: "idle",
        source: "system",
        appLabel: "System Mic",
        durationMs: null,
        startedAt: null,
        incoming: null,
        micMuted: false,
        cameraOff: true,
        cameraAvailable: false,
        micMode: "system",
        smartCall: "join",
        keys: { mic: "unmuted", camera: "idle", smartCall: "join" },
      };
  }
}

function activeNative(input: AggregatorInput) {
  const native = input.native;
  if (!native?.active) return null;
  if (native.active.app === "facetime" && !input.settings.sources.facetime) return null;
  if (native.active.app === "slack" && !input.settings.sources.slack) return null;
  return native.active;
}

function incomingNative(input: AggregatorInput) {
  const native = input.native;
  if (!native?.incoming) return null;
  if (native.incoming.app === "facetime" && !input.settings.sources.facetime) return null;
  if (native.incoming.app === "slack" && !input.settings.sources.slack) return null;
  return native.incoming;
}

function activeMeet(input: AggregatorInput) {
  if (!input.settings.sources.meet) return null;
  if (!input.meet?.inCall) return null;
  return input.meet;
}

export function resolveState(input: AggregatorInput): AggregatedState {
  const settings = input.settings ?? DEFAULT_SETTINGS;
  if (settings.previewKeyStates) {
    return previewSnapshot(settings.previewScene, { ...input, settings });
  }

  const incoming = incomingNative(input);
  const nativeActive = activeNative(input);
  const meet = activeMeet(input);

  let source: CallSource = "none";
  let micMuted = false;
  let cameraOff = true;
  let cameraAvailable = false;
  let micMode: "call" | "system" = "system";
  let startedAt: number | null = null;
  let status: AggregatedState["status"] = "idle";

  if (nativeActive) {
    source = nativeActive.app;
    micMuted = nativeActive.micMuted;
    cameraOff = nativeActive.cameraOff;
    cameraAvailable = true;
    micMode = "call";
    startedAt = nativeActive.startedAt;
    status = "in-call";
  } else if (meet) {
    source = "meet";
    micMuted = meet.micMuted;
    cameraOff = meet.cameraOff;
    cameraAvailable = true;
    micMode = "call";
    startedAt = input.callStartedAt ?? meet.updatedAt;
    status = "in-call";
  } else if (settings.sources.systemMic && input.systemMic.available) {
    source = "system";
    micMuted = input.systemMic.muted;
    cameraOff = true;
    cameraAvailable = false;
    micMode = "system";
  }

  if (incoming) {
    status = "incoming";
  }

  const smartCall = incoming ? "answer" : status === "in-call" ? "leave" : "join";
  const micKey =
    micMode === "system" ? (micMuted ? "system-muted" : "unmuted") : micMuted ? "muted" : "unmuted";
  const cameraKey = cameraAvailable ? (cameraOff ? "off" : "on") : "idle";

  return {
    status,
    source: incoming ? incoming.app : source,
    appLabel: incoming ? appLabel(incoming.app) : appLabel(source === "none" ? "system" : source),
    durationMs: status === "in-call" && startedAt ? Math.max(0, input.now - startedAt) : null,
    startedAt: status === "in-call" ? startedAt : null,
    incoming,
    micMuted,
    cameraOff,
    cameraAvailable,
    micMode,
    smartCall,
    keys: {
      mic: micKey,
      camera: cameraKey,
      smartCall,
    },
    health: input.health,
    settings,
    nextMeeting: input.nextMeeting,
    preview: false,
    updatedAt: input.now,
  };
}

export function nextCallStartedAt(
  previous: AggregatedState | null,
  meet: MeetCallState | null,
  native: NativeCallState | null,
  now: number,
): number | null {
  const inNative = Boolean(native?.active);
  const inMeet = Boolean(meet?.inCall);
  if (!inNative && !inMeet) return null;
  if (previous?.status === "in-call" && previous.startedAt) return previous.startedAt;
  if (native?.active?.startedAt) return native.active.startedAt;
  return now;
}
