import type {
  AggregatedState,
  CameraKeyState,
  MicKeyState,
  SmartCallKeyState,
} from "./types";

export const KEY_ASSET_FILES = {
  mic: {
    unmuted: "mic-unmuted",
    muted: "mic-muted",
    "system-muted": "mic-system-muted",
  },
  camera: {
    on: "camera-on",
    off: "camera-off",
    idle: "camera-idle",
  },
  smartCall: {
    join: "call-join",
    answer: "call-answer",
    leave: "call-leave",
  },
} as const;

export function micAssetName(state: MicKeyState): string {
  return KEY_ASSET_FILES.mic[state];
}

export function cameraAssetName(state: CameraKeyState): string {
  return KEY_ASSET_FILES.camera[state];
}

export function smartCallAssetName(state: SmartCallKeyState): string {
  return KEY_ASSET_FILES.smartCall[state];
}

export function keyTitles(snapshot: AggregatedState): {
  mic: string;
  camera: string;
  smartCall: string;
} {
  const mic =
    snapshot.keys.mic === "system-muted"
      ? "SYS MUTED"
      : snapshot.keys.mic === "muted"
        ? "MUTED"
        : "MIC";
  const camera =
    snapshot.keys.camera === "idle" ? "CAM" : snapshot.keys.camera === "off" ? "CAM OFF" : "CAM";
  const smartCall =
    snapshot.keys.smartCall === "answer"
      ? "ANSWER"
      : snapshot.keys.smartCall === "leave"
        ? "LEAVE"
        : "JOIN";
  return { mic, camera, smartCall };
}
