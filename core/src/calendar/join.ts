import { FALLBACK_MEET_URL, type MeetingCandidate, type Settings } from "@calldeck/protocol";
import { openUrl } from "../platform/open-url";
import { readNextMeeting } from "./reader";

export interface JoinResult {
  url: string;
  title: string;
  fallback: boolean;
  provider: string;
}

export async function joinMeeting(options: {
  settings: Settings;
  now: number;
  dbPath?: string;
  opener?: typeof openUrl;
}): Promise<JoinResult> {
  const opener = options.opener ?? openUrl;
  let meeting: MeetingCandidate | null = null;

  if (options.settings.sources.calendar) {
    const result = readNextMeeting(options.now, options.settings.calendarLookaheadMinutes, options.dbPath);
    meeting = result.meeting;
  }

  if (meeting) {
    await opener(meeting.url, {
      browserApp: options.settings.browserApp,
      provider: meeting.provider,
    });
    return {
      url: meeting.url,
      title: meeting.title,
      fallback: false,
      provider: meeting.provider,
    };
  }

  await opener(FALLBACK_MEET_URL, {
    browserApp: options.settings.browserApp,
    provider: "meet",
  });
  return {
    url: FALLBACK_MEET_URL,
    title: "New Google Meet",
    fallback: true,
    provider: "meet",
  };
}
