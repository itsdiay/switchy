import { homedir } from "node:os";
import { join } from "node:path";
import {
  APP_SUPPORT_DIRNAME,
  RUNTIME_FILENAME,
  SETTINGS_FILENAME,
  TOKEN_FILENAME,
} from "@switchy/protocol";

export function appSupportDir(): string {
  if (process.platform === "darwin") {
    return join(homedir(), "Library", "Application Support", APP_SUPPORT_DIRNAME);
  }
  return join(homedir(), ".switchy");
}

export function tokenPath(): string {
  return join(appSupportDir(), TOKEN_FILENAME);
}

export function settingsPath(): string {
  return join(appSupportDir(), SETTINGS_FILENAME);
}

export function runtimePath(): string {
  return join(appSupportDir(), RUNTIME_FILENAME);
}

export function calendarDbPath(): string {
  return join(homedir(), "Library", "Group Containers", "group.com.apple.calendar", "Calendar.sqlitedb");
}

export function calendarCachePath(): string {
  return join(appSupportDir(), "calendar-events.json");
}

export function streamDeckPluginDir(): string {
  return join(
    homedir(),
    "Library",
    "Application Support",
    "com.elgato.StreamDeck",
    "Plugins",
    "com.switchy.controls.sdPlugin",
  );
}
