import { describe, expect, it } from "vitest";
import { extractMeetingLinks, pickBestMeetingLink } from "../src/calendar/extract";

describe("calendar link extraction", () => {
  it("extracts Meet, Zoom, Slack, Teams, Webex, Whereby, Jitsi, and FaceTime links", () => {
    const text = `
      Join Meet https://meet.google.com/abc-defg-hij
      Zoom https://company.zoom.us/j/123456789?pwd=abcd
      Slack https://app.slack.com/huddle/T123/C456
      Teams https://teams.microsoft.com/l/meetup-join/19%3ameeting
      Webex https://company.webex.com/meet/david
      Whereby https://whereby.com/calldeck
      Jitsi https://meet.jit.si/CallDeckRoom
      FaceTime facetime://david@example.com
    `;
    const links = extractMeetingLinks(text);
    expect(links.map((link) => link.provider)).toEqual([
      "meet",
      "zoom",
      "slack",
      "teams",
      "webex",
      "whereby",
      "jitsi",
      "facetime",
    ]);
  });

  it("prefers a Meet link when several providers are present", () => {
    const best = pickBestMeetingLink(
      "https://company.zoom.us/j/999",
      "Notes: https://meet.google.com/aaa-bbbb-ccc.",
    );
    expect(best?.provider).toBe("meet");
    expect(best?.url).toBe("https://meet.google.com/aaa-bbbb-ccc");
  });

  it("strips trailing punctuation from copied notes", () => {
    const best = pickBestMeetingLink("See https://meet.google.com/qwe-rtyu-iop).");
    expect(best?.url).toBe("https://meet.google.com/qwe-rtyu-iop");
  });

  it("returns null when no supported meeting link exists", () => {
    expect(pickBestMeetingLink("Lunch in the kitchen", "https://example.com")).toBeNull();
  });
});
