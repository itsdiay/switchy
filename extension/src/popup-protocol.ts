import type { CallApp } from "@switchy/protocol";

export type PopupConnection = "connected" | "connecting" | "disconnected";

export interface PopupCall {
  app: CallApp;
  label: string;
  /** The call's tab, or null for a call in a desktop app. */
  tabId: number | null;
  title: string;
  startedAt: number | null;
  inFront: boolean;
  incoming: boolean;
  /** Pre-join screen: Join clicks the lobby button, and mic/camera control that tab. */
  lobby?: boolean;
}

export interface PopupTiles {
  call: { kind: "join" | "start" | "answer" | "leave"; app: CallApp; detail: string; hint?: string };
  /** `cut` is muted, or camera off. Outside a call it is how the next call will start. */
  mic: { cut: boolean; detail: string };
  camera: { cut: boolean; available: boolean; detail: string };
}

export interface PopupState {
  connection: PopupConnection;
  port: number | null;
  tokenRejected: boolean;
  call: PopupCall | null;
  /** Set whenever Switchy is connected. */
  tiles: PopupTiles | null;
}

export type PopupControl = "call" | "mic" | "camera";

export type PopupRequest =
  | { type: "popup.state" }
  /** `kind` and `tabId` are what the user saw, so a press never lands on a different call. */
  | { type: "popup.press"; control: PopupControl; kind: PopupTiles["call"]["kind"]; tabId: number | null }
  | { type: "popup.front"; tabId: number }
  | { type: "popup.reconnect" };

export interface PopupResponse {
  ok: boolean;
  state: PopupState;
  error?: string;
}
