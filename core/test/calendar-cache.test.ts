import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { readNextMeeting } from "../src/calendar/reader";

function cacheFile(body: unknown): string {
  const dir = mkdtempSync(join(tmpdir(), "switchy-cache-"));
  const path = join(dir, "calendar-events.json");
  writeFileSync(path, JSON.stringify(body));
  return path;
}

describe("EventKit calendar cache", () => {
  const now = Date.parse("2026-12-26T15:00:00Z");

  it("uses a fresh authorized EventKit cache before the Calendar database", () => {
    const cachePath = cacheFile({
      authorized: true,
      updatedAt: now - 5_000,
      events: [
        {
          id: "1",
          title: "Design sync",
          startMs: now - 60_000,
          endMs: now + 30 * 60_000,
          allDay: false,
          cancelled: false,
          declined: false,
          calendar: "Work",
          location: "https://meet.google.com/abc-defg-hij",
          notes: "",
          url: "",
          conferenceUrl: "",
        },
      ],
    });
    const result = readNextMeeting(now, 15, undefined, cachePath);
    expect(result.ok).toBe(true);
    expect(result.meeting?.url).toContain("meet.google.com/abc-defg-hij");
  });

  it("ignores a stale or unauthorized cache", () => {
    const stale = cacheFile({ authorized: true, updatedAt: now - 60 * 60_000, events: [] });
    const denied = cacheFile({ authorized: false, updatedAt: now, events: [] });
    const missingDb = join(tmpdir(), "switchy-missing-calendar.db");
    expect(readNextMeeting(now, 15, missingDb, stale).ok).toBe(false);
    expect(readNextMeeting(now, 15, missingDb, denied).ok).toBe(false);
  });
});
