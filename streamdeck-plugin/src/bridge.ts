import { readFile } from "node:fs/promises";
import { homedir } from "node:os";
import { join } from "node:path";
import {
  DEFAULT_HOST,
  DEFAULT_PORT,
  commandMessage,
  encodeMessage,
  helloMessage,
  parseMessage,
  type AggregatedState,
  type CommandName,
} from "@calldeck/protocol";

type SnapshotListener = (snapshot: AggregatedState | null, connected: boolean) => void;

function tokenPath(): string {
  if (process.platform === "darwin") {
    return join(homedir(), "Library", "Application Support", "CallDeck", "bridge.token");
  }
  return join(homedir(), ".calldeck", "bridge.token");
}

export class PluginBridge {
  private socket: WebSocket | null = null;
  snapshot: AggregatedState | null = null;
  connected = false;
  private reconnectTimer: NodeJS.Timeout | null = null;
  private listeners = new Set<SnapshotListener>();

  onChange(listener: SnapshotListener): void {
    this.listeners.add(listener);
    listener(this.snapshot, this.connected);
  }

  start(): void {
    void this.connect();
  }

  send(command: CommandName): void {
    if (this.socket?.readyState === WebSocket.OPEN) {
      this.socket.send(encodeMessage(commandMessage(command)));
    }
  }

  private emit(): void {
    for (const listener of this.listeners) listener(this.snapshot, this.connected);
  }

  private scheduleReconnect(): void {
    if (this.reconnectTimer) return;
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = null;
      void this.connect();
    }, 1500);
  }

  private async connect(): Promise<void> {
    try {
      const token = (await readFile(tokenPath(), "utf8")).trim();
      const socket = new WebSocket(`ws://${DEFAULT_HOST}:${DEFAULT_PORT}`);
      this.socket = socket;
      socket.addEventListener("open", () => {
        socket.send(encodeMessage(helloMessage("plugin", token, "streamdeck")));
      });
      socket.addEventListener("message", (event) => {
        try {
          const message = parseMessage(String(event.data));
          if (message.type === "ack" && message.ok) {
            this.connected = true;
            this.emit();
          }
          if (message.type === "snapshot") {
            this.connected = true;
            this.snapshot = message.snapshot;
            this.emit();
          }
        } catch {
          // Ignore malformed frames.
        }
      });
      socket.addEventListener("close", () => {
        this.connected = false;
        this.socket = null;
        this.emit();
        this.scheduleReconnect();
      });
      socket.addEventListener("error", () => socket.close());
    } catch {
      this.connected = false;
      this.emit();
      this.scheduleReconnect();
    }
  }
}

export const bridge = new PluginBridge();
