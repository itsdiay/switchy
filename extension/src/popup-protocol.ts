import type { WebCallApp } from "@switchy/protocol";

export type PopupConnection = "connected" | "connecting" | "disconnected";

export interface PopupCall {
  app: WebCallApp;
  tabId: number;
  title: string;
  micMuted: boolean;
  cameraOff: boolean;
  startedAt: number | null;
  inFront: boolean;
}

export interface PopupState {
  connection: PopupConnection;
  port: number | null;
  tokenRejected: boolean;
  call: PopupCall | null;
  /** Idle choice for how the next call starts. */
  preferredStartMuted: boolean;
  /** True when the daemon reports no active call. */
  idle: boolean;
}

export type PopupRequest =
  | { type: "popup.state" }
  | { type: "popup.toggleMic"; tabId: number }
  | { type: "popup.toggleCamera"; tabId: number }
  | { type: "popup.front"; tabId: number }
  | { type: "popup.reconnect" }
  | { type: "popup.toggleStartMute" };

export interface PopupResponse {
  ok: boolean;
  state: PopupState;
  error?: string;
}
