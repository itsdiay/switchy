import { createServer, type IncomingMessage, type ServerResponse } from "node:http";
import { WebSocketServer, type WebSocket } from "ws";
import {
  DEFAULT_HOST,
  DEFAULT_PORT,
  encodeMessage,
  parseMessage,
  type AggregatedState,
  type ClientRole,
  type CommandMessage,
  type DetectedTab,
  type MeetCallState,
  type MeetCommandName,
  type NativeCallState,
  type ProtocolMessage,
  type Settings,
  type SystemMicState,
  webCallApp,
} from "@switchy/protocol";
import { activeCallOwner, lobbyWeb, nextCallStartedAt, resolveState, webControlOwner } from "./aggregator";
import { joinMeeting } from "./calendar/join";
import { readNextMeeting } from "./calendar/reader";
import type { MicController } from "./mic/controller";
import type { NativeWatcher } from "./native/watcher";
import { mergeSettings, saveSettings } from "./settings";

interface ClientSession {
  socket: WebSocket;
  role: ClientRole | null;
  authenticated: boolean;
}

export interface BridgeOptions {
  token: string;
  port?: number;
  host?: string;
  settings: Settings;
  mic: MicController;
  watcher: NativeWatcher;
  calendarDbPath?: string;
  now?: () => number;
  /** Wait after a call starts before applying the camera choice, so its buttons exist. */
  cameraStartDelayMs?: number;
}

function isLocalAddress(address: string | undefined): boolean {
  return address === "127.0.0.1" || address === "::1" || address === ":ffff:127.0.0.1";
}

function originAllowed(origin: string | undefined): boolean {
  if (!origin) return true;
  if (origin.startsWith("chrome-extension://")) return true;
  if (origin.startsWith("http://127.0.0.1")) return true;
  if (origin.startsWith("http://localhost")) return true;
  return false;
}

export class SwitchyBridge {
  private readonly host: string;
  private readonly port: number;
  private readonly token: string;
  private readonly mic: MicController;
  private readonly watcher: NativeWatcher;
  private readonly calendarDbPath?: string;
  private readonly now: () => number;
  private readonly cameraStartDelayMs: number;
  private settings: Settings;
  private meet: MeetCallState | null = null;
  private tabs: DetectedTab[] = [];
  private native: NativeCallState | null = null;
  private pluginConnected = false;
  private extensionConnected = false;
  private callStartedAt: number | null = null;
  private lastSnapshot: AggregatedState | null = null;
  private calendarOk = false;
  private nextMeeting = null as AggregatedState["nextMeeting"];
  private httpServer = createServer((req, res) => this.handleHttp(req, res));
  private wss = new WebSocketServer({ noServer: true });
  private clients = new Set<ClientSession>();
  private tickTimer: NodeJS.Timeout | null = null;
  private calendarTimer: NodeJS.Timeout | null = null;
  private micTimer: NodeJS.Timeout | null = null;
  private systemMic: SystemMicState = { muted: false, method: "unavailable", available: false };
  private callSessionActive = false;
  private startMuteApplied = false;
  private userToggledThisCall = false;
  private startMuteTimer: NodeJS.Timeout | null = null;
  static readonly START_MUTE_SETTLE_MS = 1200;
  private cameraCallOwner: "web" | "native" | null = null;
  private cameraStartTimer: NodeJS.Timeout | null = null;
  /** Web call that vanished with the extension connection; it is not a new call when it returns. */
  private droppedWebCall: Pick<MeetCallState, "tabId" | "url"> | null = null;

  constructor(options: BridgeOptions) {
    this.token = options.token;
    this.port = options.port ?? DEFAULT_PORT;
    this.host = options.host ?? DEFAULT_HOST;
    this.settings = options.settings;
    this.mic = options.mic;
    this.watcher = options.watcher;
    this.calendarDbPath = options.calendarDbPath;
    this.now = options.now ?? (() => Date.now());
    this.cameraStartDelayMs = options.cameraStartDelayMs ?? 1200;
  }

  getSnapshot(): AggregatedState {
    return this.buildSnapshot();
  }

  async start(): Promise<void> {
    this.native = this.watcher.snapshot();
    this.systemMic = await this.mic.read();
    this.refreshCalendar();
    this.watcher.start();

    this.httpServer.on("upgrade", (req, socket, head) => {
      if (!isLocalAddress(req.socket.remoteAddress) || !originAllowed(req.headers.origin)) {
        socket.destroy();
        return;
      }
      this.wss.handleUpgrade(req, socket, head, (ws) => {
        this.wss.emit("connection", ws, req);
      });
    });

    this.wss.on("connection", (socket) => this.handleSocket(socket));

    await new Promise<void>((resolve, reject) => {
      this.httpServer.listen(this.port, this.host, () => resolve());
      this.httpServer.on("error", reject);
    });

    this.tickTimer = setInterval(() => this.broadcast(), 1000);
    this.calendarTimer = setInterval(() => this.refreshCalendar(), 2_000);
    this.micTimer = setInterval(() => {
      void this.refreshMic();
    }, 1500);
    this.broadcast();
  }

  async stop(): Promise<void> {
    if (this.tickTimer) clearInterval(this.tickTimer);
    if (this.calendarTimer) clearInterval(this.calendarTimer);
    if (this.startMuteTimer) clearTimeout(this.startMuteTimer);
    if (this.micTimer) clearInterval(this.micTimer);
    this.cancelCameraStart();
    this.watcher.stop();
    for (const client of this.clients) client.socket.close();
    this.clients.clear();
    await new Promise<void>((resolve) => this.wss.close(() => resolve()));
    await new Promise<void>((resolve, reject) => {
      this.httpServer.close((error) => (error ? reject(error) : resolve()));
    });
  }

  applyMeetState(state: MeetCallState | null): void {
    this.meet = state;
    if (!state?.inCall) this.droppedWebCall = null;
    this.callStartedAt = nextCallStartedAt(this.lastSnapshot, this.meet, this.native, this.now());
    this.broadcast();
  }

  applyNativeState(state: NativeCallState): void {
    this.native = state;
    this.callStartedAt = nextCallStartedAt(this.lastSnapshot, this.meet, this.native, this.now());
    this.broadcast();
  }

  private handleHttp(req: IncomingMessage, res: ServerResponse): void {
    if (!isLocalAddress(req.socket.remoteAddress)) {
      res.writeHead(403).end("localhost only");
      return;
    }

    const origin = req.headers.origin;
    if (origin && originAllowed(origin)) {
      res.setHeader("Access-Control-Allow-Origin", origin);
      res.setHeader("Vary", "Origin");
    }

    if (req.method === "OPTIONS") {
      res.writeHead(204, {
        "Access-Control-Allow-Methods": "GET, OPTIONS",
        "Access-Control-Allow-Headers": "Content-Type",
      }).end();
      return;
    }

    if (req.url === "/health") {
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(JSON.stringify({ ok: true, service: "switchy", port: this.port }));
      return;
    }

    if (req.url === "/v1/snapshot") {
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(JSON.stringify(this.buildSnapshot()));
      return;
    }

    if (req.url === "/v1/setup") {
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(
        JSON.stringify({
          nodePath: process.execPath,
          watcherPath: process.env.SWITCHY_WATCHER ?? null,
          calendarOk: this.calendarOk,
          accessibility: Boolean(this.native?.accessibilityTrusted),
          extension: this.extensionConnected,
          plugin: this.pluginConnected,
        }),
      );
      return;
    }

    if (req.url === "/v1/local-session") {
      if (origin && !origin.startsWith("chrome-extension://") && !origin.startsWith("http://127.0.0.1") && !origin.startsWith("http://localhost")) {
        res.writeHead(403).end("forbidden");
        return;
      }
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(JSON.stringify({ token: this.token, port: this.port, host: this.host }));
      return;
    }

    res.writeHead(404).end("not found");
  }

  private handleSocket(socket: WebSocket): void {
    const session: ClientSession = { socket, role: null, authenticated: false };
    this.clients.add(session);

    socket.on("message", (data) => {
      void this.onClientMessage(session, String(data));
    });
    socket.on("close", () => {
      this.clients.delete(session);
      this.recomputeConnections();
      this.broadcast();
    });
  }

  private async onClientMessage(session: ClientSession, raw: string): Promise<void> {
    let message: ProtocolMessage;
    try {
      message = parseMessage(raw);
    } catch (error) {
      session.socket.send(
        encodeMessage({
          v: 1,
          type: "error",
          error: error instanceof Error ? error.message : String(error),
        }),
      );
      return;
    }

    if (message.type === "hello") {
      if (message.token !== this.token) {
        session.socket.send(encodeMessage({ v: 1, type: "error", error: "invalid token" }));
        session.socket.close();
        return;
      }
      session.authenticated = true;
      session.role = message.role;
      this.recomputeConnections();
      session.socket.send(encodeMessage({ v: 1, type: "ack", ok: true }));
      session.socket.send(encodeMessage({ v: 1, type: "snapshot", snapshot: this.buildSnapshot() }));
      this.broadcast();
      return;
    }

    if (!session.authenticated) {
      session.socket.send(encodeMessage({ v: 1, type: "error", error: "hello required" }));
      return;
    }

    if (message.type === "meet.state" && session.role === "extension") {
      this.extensionConnected = true;
      this.tabs = message.tabs ?? [];
      this.applyMeetState(message.state);
      return;
    }

    if (message.type === "native.state" && (session.role === "watcher" || session.role === "cli")) {
      this.applyNativeState(message.state);
      return;
    }

    if (message.type === "command") {
      await this.handleCommand(message);
      session.socket.send(encodeMessage({ v: 1, type: "ack", ok: true }));
    }
  }

  private async handleCommand(message: CommandMessage): Promise<void> {
    if (this.settings.previewKeyStates && message.command !== "updateSettings" && message.command !== "setPreview") {
      return;
    }

    switch (message.command) {
      case "toggleMic":
        await this.toggleMic();
        break;
      case "toggleCamera":
        await this.toggleCamera();
        break;
      case "smartCall":
        await this.smartCall();
        break;
      case "joinMeeting":
        await this.joinOrEnterLobby();
        break;
      case "leaveCall":
        this.leaveCall();
        break;
      case "answerCall":
        this.watcher.send("answerCall");
        this.sendToRole("watcher", { v: 1, type: "native.command", command: "answerCall" });
        break;
      case "focusTab": {
        const tab = this.tabs.find((item) => item.tabId === message.tabId);
        if (tab) {
          this.sendToRole("extension", { v: 1, type: "meet.command", command: "focusTab", app: tab.app, tabId: tab.tabId });
        }
        break;
      }
      case "updateSettings":
        this.settings = mergeSettings(this.settings, message.settings);
        await saveSettings(this.settings);
        this.refreshCalendar();
        this.broadcast();
        break;
      case "setPreview":
        this.settings = mergeSettings(this.settings, {
          previewKeyStates: message.settings?.previewKeyStates ?? this.settings.previewKeyStates,
          previewScene: message.previewScene ?? this.settings.previewScene,
        });
        await saveSettings(this.settings);
        this.broadcast();
        break;
    }
  }

  private controlOwner(): "native" | "web" | "system" {
    return webControlOwner(this.meet, this.native, this.settings, this.tabs);
  }

  private inLobby(): boolean {
    return Boolean(lobbyWeb({ meet: this.meet, settings: this.settings, tabs: this.tabs }));
  }

  private async toggleMic(): Promise<void> {
    const owner = this.controlOwner();
    if (owner === "web" || owner === "native") {
      // In a call or lobby, Mute only toggles that call. Never the macOS system mic.
      if (owner === "web" && this.meet?.inCall) this.userToggledThisCall = true;
      if (owner === "native") this.userToggledThisCall = true;
      this.sendCallMicCommand(owner, "toggleMic");
      return;
    }
    // Idle (or ringing): Mute chooses how the next call should start.
    this.settings = mergeSettings(this.settings, {
      preferredStartMuted: !this.settings.preferredStartMuted,
    });
    await saveSettings(this.settings);
    this.broadcast();
  }

  private sendCallMicCommand(owner: "web" | "native", command: "toggleMic" | "muteMic"): void {
    if (owner === "web") {
      this.sendWebCommand(command);
      return;
    }
    this.watcher.send(command);
    this.sendToRole("watcher", { v: 1, type: "native.command", command });
  }

  /** The extension reconnected during this web call, so it is not a new call. */
  private isReturningWebCall(): boolean {
    return (
      this.droppedWebCall !== null &&
      this.droppedWebCall.tabId === this.meet?.tabId &&
      this.droppedWebCall.url === this.meet?.url
    );
  }

  /**
   * Mutes a call's mic once when it starts, if the key was set to Muted.
   * It never unmutes. Runs after a short settle delay so the call's initial
   * mic state is reported first.
   */
  private trackCallStart(): void {
    const snapshot = this.buildSnapshot();
    const inCall = snapshot.status === "in-call" && !snapshot.preview;
    if (!inCall) {
      if (this.callSessionActive) {
        this.callSessionActive = false;
        this.userToggledThisCall = false;
        this.startMuteApplied = false;
        if (this.startMuteTimer) clearTimeout(this.startMuteTimer);
        this.startMuteTimer = null;
      }
      return;
    }
    if (this.callSessionActive) return;
    this.callSessionActive = true;
    this.userToggledThisCall = false;
    this.startMuteApplied = false;
    if (this.startMuteTimer) clearTimeout(this.startMuteTimer);
    if (
      activeCallOwner(this.meet, this.native, this.settings) === "web" &&
      this.isReturningWebCall()
    ) {
      return;
    }
    this.startMuteTimer = setTimeout(() => {
      this.startMuteTimer = null;
      this.applyStartMute();
    }, SwitchyBridge.START_MUTE_SETTLE_MS);
  }

  private applyStartMute(): void {
    if (!this.callSessionActive || this.startMuteApplied) return;
    this.startMuteApplied = true;
    if (this.userToggledThisCall) return;
    const snapshot = this.buildSnapshot();
    if (snapshot.status !== "in-call" || snapshot.preview) return;
    const owner = activeCallOwner(this.meet, this.native, this.settings);
    if (owner !== "web" && owner !== "native") return;
    // Only ever mute. An explicit "mute" leaves a call that is already muted, or unreadable, alone.
    if (!this.settings.preferredStartMuted || snapshot.micMuted) return;
    this.sendCallMicCommand(owner, "muteMic");
  }

  private async toggleCamera(): Promise<void> {
    const snapshot = this.buildSnapshot();
    if (!snapshot.cameraAvailable) {
      // An iPhone call has no camera to choose for.
      if (snapshot.keys.camera === "idle") return;
      this.settings = mergeSettings(this.settings, {
        preferredStartCameraOff: !this.settings.preferredStartCameraOff,
      });
      await saveSettings(this.settings);
      this.broadcast();
      return;
    }
    // A press during the call wins over the choice made before it.
    this.cancelCameraStart();
    const owner = this.controlOwner();
    if (owner === "web") {
      this.sendWebCommand("toggleCamera");
      return;
    }
    if (owner === "native") {
      this.watcher.send("toggleCamera");
      this.sendToRole("watcher", { v: 1, type: "native.command", command: "toggleCamera" });
    }
  }

  /**
   * Turns the camera off once when a call starts, if the key was set to Off.
   * It never turns a camera on, and sends an explicit "off" rather than a toggle,
   * so a call whose camera is already off (or can't be read) is left alone.
   */
  private trackCameraStart(): void {
    const active = activeCallOwner(this.meet, this.native, this.settings);
    const owner = active === "system" ? null : active;
    if (owner === this.cameraCallOwner) return;
    this.cameraCallOwner = owner;
    this.cancelCameraStart();
    if (!owner || !this.settings.preferredStartCameraOff || this.settings.previewKeyStates) return;
    if (owner === "web" && this.isReturningWebCall()) return;
    this.cameraStartTimer = setTimeout(() => {
      this.cameraStartTimer = null;
      if (owner === "web") {
        this.sendWebCommand("turnCameraOff");
        return;
      }
      this.watcher.send("turnCameraOff");
      this.sendToRole("watcher", { v: 1, type: "native.command", command: "turnCameraOff" });
    }, this.cameraStartDelayMs);
  }

  private cancelCameraStart(): void {
    if (this.cameraStartTimer) clearTimeout(this.cameraStartTimer);
    this.cameraStartTimer = null;
  }

  private sendWebCommand(command: MeetCommandName): void {
    this.sendToRole("extension", {
      v: 1,
      type: "meet.command",
      command,
      app: webCallApp(this.meet),
    });
  }

  private async joinOrEnterLobby(): Promise<void> {
    if (this.inLobby()) {
      this.sendWebCommand("join");
      return;
    }
    await joinMeeting({
      settings: this.settings,
      now: this.now(),
      dbPath: this.calendarDbPath,
    });
  }

  private async smartCall(): Promise<void> {
    const snapshot = this.buildSnapshot();
    if (snapshot.smartCall === "answer") {
      this.watcher.send("answerCall");
      this.sendToRole("watcher", { v: 1, type: "native.command", command: "answerCall" });
      return;
    }
    if (snapshot.smartCall === "leave") {
      this.leaveCall();
      return;
    }
    await this.joinOrEnterLobby();
  }

  private leaveCall(): void {
    const owner = activeCallOwner(this.meet, this.native, this.settings);
    if (owner === "web") {
      this.sendWebCommand("leaveCall");
      return;
    }
    if (owner === "native") {
      this.watcher.send("leaveCall");
      this.sendToRole("watcher", { v: 1, type: "native.command", command: "leaveCall" });
    }
  }

  private sendToRole(role: ClientRole, message: ProtocolMessage): void {
    const encoded = encodeMessage(message);
    for (const client of this.clients) {
      if (client.authenticated && client.role === role) {
        client.socket.send(encoded);
      }
    }
  }

  private recomputeConnections(): void {
    this.pluginConnected = [...this.clients].some((client) => client.authenticated && client.role === "plugin");
    this.extensionConnected = [...this.clients].some(
      (client) => client.authenticated && client.role === "extension",
    );
    if (!this.extensionConnected) {
      if (this.meet?.inCall) this.droppedWebCall = { tabId: this.meet.tabId, url: this.meet.url };
      this.meet = null;
      this.tabs = [];
    }
  }

  private refreshCalendar(): void {
    const result = readNextMeeting(
      this.now(),
      this.settings.calendarLookaheadMinutes,
      this.calendarDbPath,
    );
    this.calendarOk = result.ok;
    this.nextMeeting = this.settings.sources.calendar && result.ok ? result.meeting : null;
  }

  private async refreshMic(): Promise<void> {
    try {
      this.systemMic = await this.mic.read();
    } catch {
      this.systemMic = { muted: false, method: "unavailable", available: false };
    }
  }

  private buildSnapshot(): AggregatedState {
    const snapshot = resolveState({
      meet: this.meet,
      native: this.native,
      systemMic: this.systemMic,
      settings: this.settings,
      health: {
        daemon: true,
        plugin: this.pluginConnected,
        extension: this.extensionConnected,
        accessibility: Boolean(this.native?.accessibilityTrusted),
        calendar: this.calendarOk,
        watcher: Boolean(this.native && this.native.updatedAt > 0),
      },
      nextMeeting: this.nextMeeting,
      now: this.now(),
      callStartedAt: this.callStartedAt,
      tabs: this.tabs,
    });
    this.lastSnapshot = snapshot;
    return snapshot;
  }

  private broadcast(): void {
    this.trackCallStart();
    this.trackCameraStart();
    const snapshot = this.buildSnapshot();
    const encoded = encodeMessage({ v: 1, type: "snapshot", snapshot });
    for (const client of this.clients) {
      if (client.authenticated) client.socket.send(encoded);
    }
  }
}
