import {
  DEFAULT_SETTINGS,
  appLabel,
  type AggregatedState,
  type CallApp,
  type Settings,
} from "@switchy/protocol";
import type { PopupCall, PopupTiles } from "./popup-protocol";

/** Short enough for a tile. */
function tileName(app: CallApp): string {
  return app === "teams" ? "Teams" : appLabel(app);
}

function leaveNoun(app: CallApp): string {
  if (app === "meet" || app === "zoom" || app === "teams") return "meeting";
  return app === "slack" ? "huddle" : "call";
}

function countdown(startMs: number, now: number): string {
  const minutes = Math.ceil((startMs - now) / 60_000);
  return minutes > 0 ? `in ${minutes} min` : "now";
}

/** The Mic and Camera tiles outside a call: how the next one will start. */
function startTiles(settings: Settings): Pick<PopupTiles, "mic" | "camera"> {
  const muted = settings.preferredStartMuted === true;
  const off = settings.preferredStartCameraOff === true;
  return {
    mic: { cut: muted, detail: muted ? "Starts muted" : "Starts unmuted" },
    camera: { cut: off, available: true, detail: off ? "Starts off" : "Starts on" },
  };
}

/** A call outside the browser. Web calls are read from their tab, which is fresher than the daemon. */
export function desktopCall(snapshot: AggregatedState | null): PopupCall | null {
  if (!snapshot || snapshot.preview || snapshot.status === "idle") return null;
  if (snapshot.callLocation === "web") return null;
  const app = snapshot.incoming?.app ?? snapshot.source;
  if (app === "system" || app === "none") return null;
  const label = snapshot.via === "iphone" ? "iPhone call" : appLabel(app);
  const incoming = snapshot.status === "incoming";
  return {
    app,
    label,
    tabId: null,
    title: snapshot.callTitle || label,
    startedAt: incoming ? null : snapshot.startedAt,
    inFront: false,
    incoming,
  };
}

export function callTiles(
  call: PopupCall | null,
  controls: { micMuted: boolean; cameraOff: boolean; cameraAvailable: boolean },
  snapshot: AggregatedState | null,
  now: number,
): PopupTiles {
  const settings = snapshot?.settings ?? DEFAULT_SETTINGS;
  if (call?.incoming) {
    const iphone = snapshot?.via === "iphone";
    const start = startTiles(settings);
    return {
      call: { kind: "answer", app: call.app, detail: iphone ? "iPhone call" : tileName(call.app) },
      mic: start.mic,
      camera: iphone ? { cut: false, available: false, detail: "Unavailable" } : start.camera,
    };
  }
  if (call) {
    const liveControls = {
      mic: { cut: controls.micMuted, detail: controls.micMuted ? "Muted" : "On" },
      camera: controls.cameraAvailable
        ? { cut: controls.cameraOff, available: true, detail: controls.cameraOff ? "Off" : "On" }
        : { cut: false, available: false, detail: "Unavailable" },
    };
    if (call.lobby) {
      return {
        call: { kind: "join", app: call.app, detail: leaveNoun(call.app) },
        ...liveControls,
      };
    }
    return {
      call: { kind: "leave", app: call.app, detail: leaveNoun(call.app) },
      ...liveControls,
    };
  }
  const app = settings.defaultCallApp ?? "meet";
  const meeting = settings.sources.calendar ? snapshot?.nextMeeting : null;
  return {
    call: meeting
      ? { kind: "join", app, detail: countdown(meeting.startMs, now), hint: meeting.title }
      : { kind: "start", app, detail: tileName(app) },
    ...startTiles(settings),
  };
}
