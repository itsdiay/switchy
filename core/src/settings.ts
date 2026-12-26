import { mkdir, readFile, writeFile } from "node:fs/promises";
import {
  DEFAULT_SETTINGS,
  PREVIEW_SCENES,
  isDefaultCallApp,
  type PreviewScene,
  type Settings,
} from "@switchy/protocol";
import { appSupportDir, settingsPath } from "./paths";

function clampLookahead(value: unknown): number {
  const numeric = typeof value === "number" ? value : Number(value);
  if (!Number.isFinite(numeric)) return DEFAULT_SETTINGS.calendarLookaheadMinutes;
  return Math.min(120, Math.max(1, Math.round(numeric)));
}

function asBoolean(value: unknown, fallback: boolean): boolean {
  return typeof value === "boolean" ? value : fallback;
}

export function normalizeSettings(input: Partial<Settings> | null | undefined): Settings {
  const sources: Partial<Settings["sources"]> = input?.sources ?? {};
  const previewScene = PREVIEW_SCENES.includes(input?.previewScene as PreviewScene)
    ? (input?.previewScene as PreviewScene)
    : DEFAULT_SETTINGS.previewScene;

  return {
    sources: {
      meet: asBoolean(sources.meet, DEFAULT_SETTINGS.sources.meet),
      slack: asBoolean(sources.slack, DEFAULT_SETTINGS.sources.slack),
      facetime: asBoolean(sources.facetime, DEFAULT_SETTINGS.sources.facetime),
      zoom: asBoolean(sources.zoom, DEFAULT_SETTINGS.sources.zoom),
      discord: asBoolean(sources.discord, DEFAULT_SETTINGS.sources.discord),
      telegram: asBoolean(sources.telegram, DEFAULT_SETTINGS.sources.telegram),
      whatsapp: asBoolean(sources.whatsapp, DEFAULT_SETTINGS.sources.whatsapp),
      teams: asBoolean(sources.teams, DEFAULT_SETTINGS.sources.teams),
      systemMic: asBoolean(sources.systemMic, DEFAULT_SETTINGS.sources.systemMic),
      calendar: asBoolean(sources.calendar, DEFAULT_SETTINGS.sources.calendar),
    },
    calendarLookaheadMinutes: clampLookahead(input?.calendarLookaheadMinutes),
    browserApp:
      typeof input?.browserApp === "string" && input.browserApp.trim()
        ? input.browserApp.trim()
        : DEFAULT_SETTINGS.browserApp,
    defaultCallApp: isDefaultCallApp(input?.defaultCallApp)
      ? input.defaultCallApp
      : DEFAULT_SETTINGS.defaultCallApp,
    previewKeyStates: asBoolean(input?.previewKeyStates, DEFAULT_SETTINGS.previewKeyStates),
    previewScene,
    preferredStartMuted: asBoolean(input?.preferredStartMuted, DEFAULT_SETTINGS.preferredStartMuted),
    preferredStartCameraOff: asBoolean(
      input?.preferredStartCameraOff,
      DEFAULT_SETTINGS.preferredStartCameraOff,
    ),
    callStartBanner: asBoolean(input?.callStartBanner, DEFAULT_SETTINGS.callStartBanner),
  };
}

export function mergeSettings(current: Settings, patch: Partial<Settings> | undefined): Settings {
  if (!patch) return current;
  const merged = normalizeSettings({
    ...current,
    ...patch,
    sources: {
      ...current.sources,
      ...(patch.sources ?? {}),
    },
  });
  if (!merged.sources[merged.defaultCallApp]) {
    const order = ["meet", "zoom", "teams", "slack", "facetime", "discord", "telegram", "whatsapp"] as const;
    const enabled = order.find((app) => merged.sources[app]);
    if (enabled) merged.defaultCallApp = enabled;
  }
  return merged;
}

export async function loadSettings(): Promise<Settings> {
  try {
    const raw = await readFile(settingsPath(), "utf8");
    return normalizeSettings(JSON.parse(raw) as Partial<Settings>);
  } catch {
    return { ...DEFAULT_SETTINGS, sources: { ...DEFAULT_SETTINGS.sources } };
  }
}

export async function saveSettings(settings: Settings): Promise<void> {
  await mkdir(appSupportDir(), { recursive: true });
  await writeFile(settingsPath(), `${JSON.stringify(settings, null, 2)}\n`, "utf8");
}
