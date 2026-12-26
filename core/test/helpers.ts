import { DEFAULT_SETTINGS, type HealthState, type Settings } from "@calldeck/protocol";
import type { AggregatorInput } from "../src/aggregator";

export const healthy: HealthState = {
  daemon: true,
  plugin: true,
  extension: true,
  accessibility: true,
  calendar: true,
  watcher: true,
};

export function baseInput(overrides: Partial<AggregatorInput> = {}): AggregatorInput {
  const settings: Settings = {
    ...DEFAULT_SETTINGS,
    sources: { ...DEFAULT_SETTINGS.sources },
    ...overrides.settings,
  };
  return {
    meet: null,
    native: {
      accessibilityTrusted: true,
      incoming: null,
      active: null,
      updatedAt: 1,
    },
    systemMic: { muted: false, method: "mute", available: true },
    settings,
    health: healthy,
    nextMeeting: null,
    now: 1_700_000_000_000,
    callStartedAt: null,
    ...overrides,
  };
}
