import type {
  AggregatedState,
  CallApp,
  CallSource,
  CameraKeyState,
  DetectedApp,
  DetectedTab,
  HealthState,
  MeetCallState,
  MeetingCandidate,
  NativeCallApp,
  NativeCallState,
  PreviewScene,
  Settings,
  SystemMicState,
} from "@switchy/protocol";
import { DEFAULT_SETTINGS, NATIVE_CALL_APPS, appLabel, webCallApp } from "@switchy/protocol";

export interface AggregatorInput {
  meet: MeetCallState | null;
  native: NativeCallState | null;
  systemMic: SystemMicState;
  settings: Settings;
  health: HealthState;
  nextMeeting: MeetingCandidate | null;
  now: number;
  callStartedAt: number | null;
  /** Every open call tab the extension sees, not only the one with the call. */
  tabs?: DetectedTab[];
}

function sourceEnabled(settings: Settings, app: CallApp): boolean {
  return settings.sources[app] !== false;
}

/** The open apps and call tabs of the sources that are switched on, busiest first. */
function detectedCalls(input: AggregatorInput): AggregatedState["detected"] {
  const { native, settings } = input;
  const status = (app: NativeCallApp): DetectedApp["status"] =>
    native?.incoming?.app === app ? "incoming" : native?.active?.app === app ? "in-call" : "idle";
  const apps = NATIVE_CALL_APPS.map((app) => ({ app, status: status(app) })).filter(
    // A call can also ring through macOS while its app is closed.
    ({ app, status }) => sourceEnabled(settings, app) && (status !== "idle" || native?.running?.includes(app)),
  );
  const tabs = (input.tabs ?? [])
    .filter((tab) => sourceEnabled(settings, tab.app))
    .map((tab) => ({ ...tab, title: cleanWebTitle(tab.title, tab.app) || tab.title || appLabel(tab.app) }));
  const order = ["incoming", "in-call", "lobby", "idle"];
  const busiestFirst = (a: { status: string }, b: { status: string }) => order.indexOf(a.status) - order.indexOf(b.status);
  return { apps: apps.sort(busiestFirst), tabs: tabs.sort(busiestFirst) };
}

/** Outside a call the camera key shows how the next call should start. */
function startCameraKey(settings: Settings): CameraKeyState {
  return settings.preferredStartCameraOff ? "off" : "on";
}

function previewSnapshot(scene: PreviewScene, base: AggregatorInput): AggregatedState {
  const now = base.now;
  const common = {
    health: base.health,
    settings: base.settings,
    nextMeeting: base.nextMeeting,
    detected: detectedCalls(base),
    preview: true,
    updatedAt: now,
  };

  if (scene === "start") {
    const idle = previewSnapshot("idle", base);
    return { ...idle, smartCall: "start", keys: { ...idle.keys, smartCall: "start" }, nextMeeting: null };
  }
  const incomingApps: Partial<Record<PreviewScene, CallApp>> = {
    "incoming-meet": "meet",
    "incoming-teams": "teams",
    "incoming-discord": "discord",
    "incoming-telegram": "telegram",
    "incoming-whatsapp": "whatsapp",
    "incoming-iphone": "facetime",
  };
  const previewApp = incomingApps[scene];
  if (previewApp) {
    const snapshot = incomingPreview(common, base, previewApp, scene === "incoming-iphone" ? "iPhone Call" : appLabel(previewApp));
    if (scene === "incoming-iphone") {
      return {
        ...snapshot,
        appLabel: "iPhone call",
        via: "iphone",
        callTitle: "iPhone call",
        incoming: { app: "facetime", label: "iPhone Call", via: "iphone" },
        keys: { ...snapshot.keys, camera: "idle" },
      };
    }
    return snapshot;
  }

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
        micMode: "start",
        smartCall: "join",
        keys: { mic: "muted", camera: startCameraKey(base.settings), smartCall: "join" },
      };
    case "meet-live":
      return livePreview(common, "meet", now, 12 * 60_000, false, false);
    case "meet-muted":
      return livePreview(common, "meet", now, 4 * 60_000, true, true);
    case "incoming-facetime":
      return incomingPreview(common, base, "facetime", "FaceTime");
    case "incoming-slack":
      return incomingPreview(common, base, "slack", "Slack huddle");
    case "incoming-zoom":
      return incomingPreview(common, base, "zoom", "Zoom");
    case "facetime-live":
      return livePreview(common, "facetime", now, 90_000, false, false);
    case "slack-live":
      return livePreview(common, "slack", now, 8 * 60_000, true, false);
    case "zoom-live":
      return livePreview(common, "zoom", now, 6 * 60_000, false, false);
    case "discord-live":
      return livePreview(common, "discord", now, 5 * 60_000, true, false);
    case "teams-live":
      return livePreview(common, "teams", now, 7 * 60_000, false, true);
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
        micMuted: base.settings.preferredStartMuted,
        cameraOff: true,
        cameraAvailable: false,
        micMode: "start",
        smartCall: "join",
        keys: { mic: base.settings.preferredStartMuted ? "muted" : "unmuted", camera: startCameraKey(base.settings), smartCall: "join" },
      };
  }
}

function livePreview(
  common: Pick<AggregatedState, "health" | "settings" | "nextMeeting" | "detected" | "preview" | "updatedAt">,
  source: CallApp,
  now: number,
  durationMs: number,
  micMuted: boolean,
  cameraOff: boolean,
): AggregatedState {
  return {
    ...common,
    status: "in-call",
    source,
    appLabel: appLabel(source),
    callLocation: source === "meet" ? "web" : "desktop",
    callTitle: appLabel(source),
    durationMs,
    startedAt: now - durationMs,
    incoming: null,
    micMuted,
    cameraOff,
    cameraAvailable: true,
    micMode: "call",
    smartCall: "leave",
    keys: {
      mic: micMuted ? "muted" : "unmuted",
      camera: cameraOff ? "off" : "on",
      smartCall: "leave",
    },
  };
}

function incomingPreview(
  common: Pick<AggregatedState, "health" | "settings" | "nextMeeting" | "detected" | "preview" | "updatedAt">,
  base: AggregatorInput,
  app: CallApp,
  label: string,
): AggregatedState {
  return {
    ...common,
    status: "incoming",
    source: app,
    appLabel: appLabel(app),
    callLocation: app === "meet" ? "web" : "desktop",
    callTitle: appLabel(app),
    durationMs: null,
    startedAt: null,
    incoming: { app, label },
    micMuted: base.settings.preferredStartMuted,
    cameraOff: true,
    cameraAvailable: false,
    micMode: "start",
    smartCall: "answer",
    keys: {
      mic: base.settings.preferredStartMuted ? "muted" : "unmuted",
      camera: startCameraKey(base.settings),
      smartCall: "answer",
    },
  };
}

function isIPhone(call: { app: string; label: string; via?: "iphone" }): boolean {
  return call.app === "facetime" && (call.via === "iphone" || call.label === "iPhone Call");
}

function cleanWebTitle(title: string, app: CallApp): string {
  const cleaned = title
    .replace(/^(?:\(\d+\)\s*)/, "")
    .replace(/\s*[|–—-]\s*(?:Microsoft Teams|Google Meet|Zoom)\s*$/i, "")
    .replace(/^(?:Meet|Google Meet|Zoom|Microsoft Teams)\s*[-–—|:]\s*/i, "")
    .trim();
  if (!cleaned) return "";
  if (/^[a-z]{3}-[a-z]{4}-[a-z]{3}$/i.test(cleaned)) return "";
  if (/^(?:meet|google meet|zoom|zoom meeting|zoom web|teams|microsoft teams)$/i.test(cleaned)) return "";
  return cleaned || appLabel(app);
}

function activeNative(input: AggregatorInput) {
  const native = input.native;
  if (!native?.active) return null;
  if (!sourceEnabled(input.settings, native.active.app)) return null;
  return native.active;
}

function incomingNative(input: AggregatorInput) {
  const native = input.native;
  if (!native?.incoming) return null;
  if (!sourceEnabled(input.settings, native.incoming.app)) return null;
  return native.incoming;
}

function activeWeb(input: AggregatorInput) {
  if (!input.meet?.inCall) return null;
  const app = webCallApp(input.meet);
  if (!sourceEnabled(input.settings, app)) return null;
  return { state: input.meet, app };
}

/** A pre-join tab whose mic, camera, and join button can be used without treating it as a call. */
export function lobbyWeb(input: Pick<AggregatorInput, "meet" | "tabs" | "settings">) {
  const meet = input.meet;
  if (!meet || meet.inCall) return null;
  const app = webCallApp(meet);
  if (!sourceEnabled(input.settings, app)) return null;
  const tabLobby = (input.tabs ?? []).some((tab) => tab.tabId === meet.tabId && tab.status === "lobby");
  if (!meet.lobby && !tabLobby) return null;
  return { state: meet, app };
}

export function resolveState(input: AggregatorInput): AggregatedState {
  const settings = input.settings ?? DEFAULT_SETTINGS;
  if (settings.previewKeyStates) {
    return previewSnapshot(settings.previewScene, { ...input, settings });
  }

  const incoming = incomingNative(input);
  const nativeActive = activeNative(input);
  const web = activeWeb(input);
  const lobby = nativeActive || web ? null : lobbyWeb({ ...input, settings });

  let source: CallSource = "none";
  let micMuted = false;
  let cameraOff = true;
  let cameraAvailable = false;
  let micMode: AggregatedState["micMode"] = "start";
  let startedAt: number | null = null;
  let status: AggregatedState["status"] = "idle";

  if (nativeActive) {
    source = nativeActive.app;
    micMuted = nativeActive.micMuted;
    cameraOff = nativeActive.cameraOff;
    cameraAvailable = !isIPhone(nativeActive);
    micMode = "call";
    startedAt = nativeActive.startedAt;
    status = "in-call";
  } else if (web) {
    source = web.app;
    micMuted = web.state.micMuted;
    cameraOff = web.state.cameraOff;
    cameraAvailable = true;
    micMode = "call";
    startedAt = input.callStartedAt ?? web.state.updatedAt;
    status = "in-call";
  } else if (lobby) {
    // Live lobby controls, without starting the call timer or banner.
    source = lobby.app;
    micMuted = lobby.state.micMuted;
    cameraOff = lobby.state.cameraOff;
    cameraAvailable = true;
    micMode = "call";
  } else {
    // Idle: the mic key shows the starting mute state for the next call.
    source = "none";
    micMuted = settings.preferredStartMuted;
    cameraOff = true;
    cameraAvailable = false;
    micMode = "start";
  }

  if (incoming) {
    status = "incoming";
    cameraAvailable = false;
  }

  const nextMeeting = settings.sources.calendar ? input.nextMeeting : null;
  const smartCall = incoming
    ? "answer"
    : status === "in-call"
      ? "leave"
      : lobby || nextMeeting
        ? "join"
        : "start";

  const displayedNative = incoming ?? nativeActive;
  const displayedApp = incoming ? incoming.app : source;
  const iphone = displayedNative ? isIPhone(displayedNative) : false;
  const calendarMeeting =
    nextMeeting &&
    nextMeeting.provider === displayedApp &&
    nextMeeting.startMs <= input.now + 5 * 60_000 &&
    nextMeeting.endMs >= input.now
      ? nextMeeting
      : null;
  let callTitle: string | null = null;
  let callLocation: "web" | "desktop" | null = null;
  let callEndsAt: number | null = null;
  if (incoming) {
    callLocation = "desktop";
    callTitle = incoming.caller?.trim() || (iphone ? "iPhone call" : appLabel(incoming.app));
  } else if (nativeActive || web) {
    callLocation = nativeActive ? "desktop" : "web";
    const nativeName = nativeActive?.caller?.trim();
    const webTitle = web && !nativeActive ? cleanWebTitle(web.state.title, web.app) : "";
    if (nativeName) {
      callTitle = nativeName;
    } else if (calendarMeeting && !iphone) {
      callTitle = calendarMeeting.title;
      callEndsAt = calendarMeeting.endMs;
    } else {
      callTitle = webTitle || (iphone ? "iPhone call" : appLabel(displayedApp));
    }
  }
  const micKey = micMuted ? "muted" : "unmuted";
  const cameraKey = iphone
    ? "idle"
    : cameraAvailable
      ? cameraOff
        ? "off"
        : "on"
      : startCameraKey(settings);

  return {
    status,
    source: incoming ? incoming.app : source,
    appLabel: iphone
      ? "iPhone call"
      : incoming
        ? appLabel(incoming.app)
        : appLabel(source === "none" ? "system" : source),
    via: iphone ? "iphone" : null,
    callLocation,
    callTitle,
    callEndsAt,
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
    nextMeeting,
    detected: detectedCalls(input),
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

export function activeCallOwner(
  meet: MeetCallState | null,
  native: NativeCallState | null,
  settings: Settings,
): "native" | "web" | "system" {
  if (native?.active && sourceEnabled(settings, native.active.app)) return "native";
  if (meet?.inCall && sourceEnabled(settings, webCallApp(meet))) return "web";
  return "system";
}

/** Mic, camera, and join can target a lobby tab even though it is not an active call. */
export function webControlOwner(
  meet: MeetCallState | null,
  native: NativeCallState | null,
  settings: Settings,
  tabs: DetectedTab[] = [],
): "native" | "web" | "system" {
  const owner = activeCallOwner(meet, native, settings);
  if (owner !== "system") return owner;
  return lobbyWeb({ meet, settings, tabs }) ? "web" : "system";
}
