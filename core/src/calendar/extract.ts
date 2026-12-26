import type { MeetingProvider } from "@calldeck/protocol";

export interface ExtractedLink {
  url: string;
  provider: MeetingProvider;
}

const TRAILING_PUNCTUATION = /[),.;>'"]+$/;

const PROVIDER_PATTERNS: Array<{ provider: MeetingProvider; pattern: RegExp }> = [
  { provider: "meet", pattern: /https?:\/\/meet\.google\.com\/[a-z0-9\-?=&#/%._]+/gi },
  { provider: "zoom", pattern: /https?:\/\/(?:[a-z0-9-]+\.)?zoom\.us\/(?:j|my|w)\/[^\s<>"']+/gi },
  { provider: "slack", pattern: /https?:\/\/(?:app\.)?slack\.com\/(?:huddle|call|archives)\/[^\s<>"']+/gi },
  { provider: "slack", pattern: /slack:\/\/[^\s<>"']+/gi },
  { provider: "teams", pattern: /https?:\/\/(?:teams\.microsoft\.com|teams\.live\.com)\/[^\s<>"']+/gi },
  { provider: "webex", pattern: /https?:\/\/(?:[a-z0-9-]+\.)?webex\.com\/[^\s<>"']+/gi },
  { provider: "whereby", pattern: /https?:\/\/(?:[a-z0-9-]+\.)?whereby\.com\/[^\s<>"']+/gi },
  { provider: "jitsi", pattern: /https?:\/\/(?:meet\.jit\.si|[a-z0-9.-]*jitsi[a-z0-9.-]*)\/[^\s<>"']+/gi },
  { provider: "facetime", pattern: /facetime(?:-audio)?:\/\/[^\s<>"']+/gi },
  { provider: "facetime", pattern: /https?:\/\/facetime\.apple\.com\/join[^\s<>"']*/gi },
];

const PROVIDER_PRIORITY: MeetingProvider[] = [
  "meet",
  "zoom",
  "slack",
  "teams",
  "webex",
  "whereby",
  "jitsi",
  "facetime",
  "unknown",
];

function cleanUrl(raw: string): string {
  return raw.replace(TRAILING_PUNCTUATION, "");
}

export function extractMeetingLinks(...chunks: Array<string | null | undefined>): ExtractedLink[] {
  const found = new Map<string, ExtractedLink>();
  for (const chunk of chunks) {
    if (!chunk) continue;
    for (const { provider, pattern } of PROVIDER_PATTERNS) {
      const matches = chunk.match(pattern) ?? [];
      for (const match of matches) {
        const url = cleanUrl(match);
        if (!found.has(url)) {
          found.set(url, { url, provider });
        }
      }
    }
  }
  return [...found.values()].sort(
    (a, b) => PROVIDER_PRIORITY.indexOf(a.provider) - PROVIDER_PRIORITY.indexOf(b.provider),
  );
}

export function pickBestMeetingLink(...chunks: Array<string | null | undefined>): ExtractedLink | null {
  return extractMeetingLinks(...chunks)[0] ?? null;
}

export function providerFromUrl(url: string): MeetingProvider {
  return pickBestMeetingLink(url)?.provider ?? "unknown";
}
