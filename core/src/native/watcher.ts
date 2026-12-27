import { spawn, type ChildProcessWithoutNullStreams } from "node:child_process";
import { existsSync } from "node:fs";
import type { NativeCallState, NativeCommandName } from "@switchy/protocol";

export interface NativeWatcher {
  start(): void;
  stop(): void;
  send(command: NativeCommandName): void;
  snapshot(): NativeCallState;
}

const EMPTY_NATIVE: NativeCallState = {
  accessibilityTrusted: false,
  incoming: null,
  active: null,
  updatedAt: 0,
};

export class MemoryNativeWatcher implements NativeWatcher {
  private state: NativeCallState = {
    ...EMPTY_NATIVE,
    accessibilityTrusted: process.platform === "darwin",
    updatedAt: Date.now(),
  };

  start(): void {}
  stop(): void {}
  send(_command: NativeCommandName): void {}
  snapshot(): NativeCallState {
    return this.state;
  }
  setState(state: NativeCallState): void {
    this.state = state;
  }
}

export class ProcessNativeWatcher implements NativeWatcher {
  private child: ChildProcessWithoutNullStreams | null = null;
  private buffer = "";
  private state: NativeCallState = { ...EMPTY_NATIVE };
  private restartTimer: NodeJS.Timeout | null = null;

  constructor(
    private readonly helperPath: string,
    private readonly onChange: (state: NativeCallState) => void,
  ) {}

  snapshot(): NativeCallState {
    return this.state;
  }

  start(): void {
    if (!existsSync(this.helperPath)) {
      this.state = {
        accessibilityTrusted: false,
        incoming: null,
        active: null,
        updatedAt: Date.now(),
      };
      this.onChange(this.state);
      return;
    }
    this.spawnHelper();
  }

  stop(): void {
    if (this.restartTimer) clearTimeout(this.restartTimer);
    this.child?.kill();
    this.child = null;
  }

  send(command: NativeCommandName): void {
    if (!this.child) return;
    this.child.stdin.write(`${JSON.stringify({ command })}\n`);
  }

  private spawnHelper(): void {
    this.child = spawn(this.helperPath, [], { stdio: ["pipe", "pipe", "pipe"] });
    this.child.stdout.on("data", (chunk) => this.onStdout(String(chunk)));
    this.child.stderr.on("data", (chunk) => {
      process.stderr.write(chunk);
    });
    this.child.on("exit", () => {
      this.child = null;
      this.restartTimer = setTimeout(() => this.spawnHelper(), 1500);
    });
  }

  private onStdout(chunk: string): void {
    this.buffer += chunk;
    const lines = this.buffer.split("\n");
    this.buffer = lines.pop() ?? "";
    for (const line of lines) {
      const trimmed = line.trim();
      if (!trimmed) continue;
      try {
        const parsed = JSON.parse(trimmed) as NativeCallState;
        this.state = {
          accessibilityTrusted: Boolean(parsed.accessibilityTrusted),
          incoming: parsed.incoming ?? null,
          active: parsed.active ?? null,
          running: parsed.running,
          updatedAt: parsed.updatedAt || Date.now(),
        };
        this.onChange(this.state);
      } catch {
        // Ignore helper log lines that are not JSON state.
      }
    }
  }
}

export function createNativeWatcher(
  helperPath: string | undefined,
  onChange: (state: NativeCallState) => void,
): NativeWatcher {
  if (process.platform === "darwin" && helperPath) {
    return new ProcessNativeWatcher(helperPath, onChange);
  }
  const memory = new MemoryNativeWatcher();
  onChange(memory.snapshot());
  return memory;
}
