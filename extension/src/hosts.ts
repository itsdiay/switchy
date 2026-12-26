import type { WebCallApp } from "@switchy/protocol";

export const WEB_TAB_PATTERNS = [
  "https://meet.google.com/*",
  "https://zoom.us/wc/*",
  "https://*.zoom.us/wc/*",
  "https://app.zoom.us/wc/*",
  "https://teams.microsoft.com/*",
  "https://teams.live.com/*",
] as const;

export function matchWebAdapter(url: string | undefined | null): WebCallApp | null {
  if (!url) return null;
  let parsed: URL;
  try {
    parsed = new URL(url);
  } catch {
    return null;
  }
  if (parsed.protocol !== "https:" && parsed.protocol !== "http:") return null;

  const host = parsed.hostname.toLowerCase();
  const path = parsed.pathname;

  if (host === "meet.google.com") return "meet";

  const zoomHost = host === "zoom.us" || host === "app.zoom.us" || host.endsWith(".zoom.us");
  if (zoomHost && (path === "/wc" || path.startsWith("/wc/"))) return "zoom";

  if (host === "teams.microsoft.com" || host === "teams.live.com") return "teams";

  return null;
}

export function webAppTitle(app: WebCallApp): string {
  if (app === "zoom") return "Zoom";
  if (app === "teams") return "Microsoft Teams";
  return "Google Meet";
}
