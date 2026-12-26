import {
  FALLBACK_MEET_URL,
  type DefaultCallApp,
  isDefaultCallApp,
} from "@switchy/protocol";

export interface DefaultCallLaunch {
  app: DefaultCallApp;
  url: string;
  title: string;
  provider: string;
  macApps: string[];
}

const LAUNCH_TABLE: Record<DefaultCallApp, Omit<DefaultCallLaunch, "app">> = {
  meet: {
    url: FALLBACK_MEET_URL,
    title: "New Google Meet",
    provider: "meet",
    macApps: [],
  },
  zoom: {
    url: "zoommtg://zoom.us/start?action=start",
    title: "New Zoom meeting",
    provider: "zoom",
    macApps: ["zoom.us", "Zoom Workplace", "Zoom"],
  },
  facetime: {
    url: "facetime://",
    title: "FaceTime",
    provider: "facetime",
    macApps: ["FaceTime"],
  },
  slack: {
    url: "slack://open",
    title: "Slack",
    provider: "slack",
    macApps: ["Slack"],
  },
  discord: {
    url: "discord://-/channels/@me",
    title: "Discord",
    provider: "discord",
    macApps: ["Discord"],
  },
  teams: {
    url: "msteams://",
    title: "Microsoft Teams",
    provider: "teams",
    macApps: ["Microsoft Teams"],
  },
  whatsapp: {
    url: "whatsapp://",
    title: "WhatsApp",
    provider: "whatsapp",
    macApps: ["WhatsApp"],
  },
  telegram: {
    url: "tg://",
    title: "Telegram",
    provider: "telegram",
    macApps: ["Telegram", "Telegram Desktop"],
  },
};

export function resolveDefaultCallApp(value: unknown): DefaultCallApp {
  return isDefaultCallApp(value) ? value : "meet";
}

export function defaultCallLaunch(app: unknown): DefaultCallLaunch {
  const resolved = resolveDefaultCallApp(app);
  return { app: resolved, ...LAUNCH_TABLE[resolved] };
}
