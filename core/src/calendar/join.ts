import { type MeetingCandidate, type Settings } from "@switchy/protocol";
import { defaultCallLaunch } from "../launch/default-call";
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

  const launch = defaultCallLaunch(options.settings.defaultCallApp);
  await opener(launch.url, {
    browserApp: options.settings.browserApp,
    provider: launch.provider,
    macApps: launch.macApps,
  });
  return {
    url: launch.url,
    title: launch.title,
    fallback: true,
    provider: launch.provider,
  };
}
