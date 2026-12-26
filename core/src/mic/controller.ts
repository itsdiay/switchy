import { spawn } from "node:child_process";
import { existsSync } from "node:fs";
import type { SystemMicState } from "@calldeck/protocol";

export interface MicController {
  read(): Promise<SystemMicState>;
  setMuted(muted: boolean): Promise<SystemMicState>;
  toggle(): Promise<SystemMicState>;
}

function runCapture(command: string, args: string[]): Promise<string> {
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, { stdio: ["ignore", "pipe", "pipe"] });
    let stdout = "";
    let stderr = "";
    child.stdout.on("data", (chunk) => {
      stdout += String(chunk);
    });
    child.stderr.on("data", (chunk) => {
      stderr += String(chunk);
    });
    child.on("error", reject);
    child.on("exit", (code) => {
      if (code === 0) resolve(stdout.trim());
      else reject(new Error(stderr.trim() || `${command} exited with ${code}`));
    });
  });
}

export class MemoryMicController implements MicController {
  private state: SystemMicState;

  constructor(initial?: Partial<SystemMicState>) {
    this.state = {
      muted: initial?.muted ?? false,
      method: initial?.method ?? "mute",
      available: initial?.available ?? true,
    };
  }

  async read(): Promise<SystemMicState> {
    return { ...this.state };
  }

  async setMuted(muted: boolean): Promise<SystemMicState> {
    this.state = { ...this.state, muted };
    return this.read();
  }

  async toggle(): Promise<SystemMicState> {
    return this.setMuted(!this.state.muted);
  }
}

export class DarwinMicController implements MicController {
  private savedVolume: number | null = null;

  constructor(private readonly helperPath?: string) {}

  private helper(): string | null {
    if (this.helperPath && existsSync(this.helperPath)) return this.helperPath;
    return null;
  }

  async read(): Promise<SystemMicState> {
    const helper = this.helper();
    if (helper) {
      try {
        const raw = await runCapture(helper, ["status"]);
        return JSON.parse(raw) as SystemMicState;
      } catch {
        // Fall through to AppleScript.
      }
    }

    try {
      const mutedRaw = await runCapture("osascript", ["-e", "input muted of (get volume settings)"]);
      if (mutedRaw === "true" || mutedRaw === "false") {
        return { muted: mutedRaw === "true", method: "mute", available: true };
      }
    } catch {
      // Some devices do not expose input muted.
    }

    try {
      const volumeRaw = await runCapture("osascript", ["-e", "input volume of (get volume settings)"]);
      const volume = Number(volumeRaw);
      if (Number.isFinite(volume)) {
        return { muted: volume === 0, method: "volume", available: true };
      }
    } catch {
      // Input volume may also be unavailable.
    }

    return { muted: false, method: "unavailable", available: false };
  }

  async setMuted(muted: boolean): Promise<SystemMicState> {
    const helper = this.helper();
    if (helper) {
      try {
        const raw = await runCapture(helper, [muted ? "mute" : "unmute"]);
        return JSON.parse(raw) as SystemMicState;
      } catch {
        // Fall through to AppleScript.
      }
    }

    try {
      await runCapture("osascript", ["-e", `set volume input muted ${muted ? "true" : "false"}`]);
      const state = await this.read();
      if (state.method === "mute" && state.muted === muted) return state;
    } catch {
      // Device may not support native mute.
    }

    if (muted) {
      const current = await runCapture("osascript", ["-e", "input volume of (get volume settings)"]).catch(
        () => "",
      );
      const volume = Number(current);
      if (Number.isFinite(volume) && volume > 0) {
        this.savedVolume = volume;
      }
      await runCapture("osascript", ["-e", "set volume input volume 0"]);
      return { muted: true, method: "volume", available: true };
    }

    const restore = this.savedVolume && this.savedVolume > 0 ? this.savedVolume : 75;
    await runCapture("osascript", ["-e", `set volume input volume ${Math.round(restore)}`]);
    this.savedVolume = null;
    return { muted: false, method: "volume", available: true };
  }

  async toggle(): Promise<SystemMicState> {
    const current = await this.read();
    return this.setMuted(!current.muted);
  }
}

export function createMicController(helperPath?: string): MicController {
  if (process.platform === "darwin") {
    return new DarwinMicController(helperPath);
  }
  return new MemoryMicController();
}
