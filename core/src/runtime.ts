import { existsSync } from "node:fs";
import { readFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { runtimePath } from "./paths";

export interface RuntimeConfig {
  watcherPath?: string;
  audioHelperPath?: string;
  port?: number;
}

export async function loadRuntimeConfig(): Promise<RuntimeConfig> {
  const fromEnv: RuntimeConfig = {
    watcherPath: process.env.SWITCHY_WATCHER,
    audioHelperPath: process.env.SWITCHY_AUDIO,
    port: process.env.SWITCHY_PORT ? Number(process.env.SWITCHY_PORT) : undefined,
  };

  try {
    const raw = await readFile(runtimePath(), "utf8");
    const parsed = JSON.parse(raw) as RuntimeConfig;
    return { ...parsed, ...fromEnv };
  } catch {
    const here = dirname(fileURLToPath(import.meta.url));
    const candidates = [
      join(here, "..", "..", "macos-app", "Switchy.app", "Contents", "MacOS"),
      join(here, "..", "helpers"),
    ];
    for (const dir of candidates) {
      const watcherPath = join(dir, "SwitchyWatcher");
      const audioHelperPath = join(dir, "SwitchyAudio");
      if (existsSync(watcherPath) || existsSync(audioHelperPath)) {
        return {
          watcherPath: existsSync(watcherPath) ? watcherPath : fromEnv.watcherPath,
          audioHelperPath: existsSync(audioHelperPath) ? audioHelperPath : fromEnv.audioHelperPath,
          port: fromEnv.port,
        };
      }
    }
    return fromEnv;
  }
}
