import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { DatabaseSync } from "node:sqlite";
import { APPLE_EPOCH_OFFSET_SECONDS } from "@calldeck/protocol";
import { describe, expect, it } from "vitest";
import { readCalendarEvents, selectJoinableMeeting } from "../src/calendar/reader";

function apple(ms: number): number {
  return ms / 1000 - APPLE_EPOCH_OFFSET_SECONDS;
}

function createModernDb(): string {
  const dir = mkdtempSync(join(tmpdir(), "calldeck-cal-"));
  const dbPath = join(dir, "Calendar.sqlitedb");
  const db = new DatabaseSync(dbPath);
  db.exec(`
    CREATE TABLE Calendar (ROWID INTEGER PRIMARY KEY, title TEXT, store_id INTEGER);
    CREATE TABLE Store (ROWID INTEGER PRIMARY KEY, name TEXT, type INTEGER, disabled INTEGER);
    CREATE TABLE Location (ROWID INTEGER PRIMARY KEY, title TEXT);
    CREATE TABLE CalendarItem (
      ROWID INTEGER PRIMARY KEY,
      summary TEXT,
      description TEXT,
      start_date REAL,
      end_date REAL,
      all_day INTEGER,
      calendar_id INTEGER,
      location_id INTEGER,
      status INTEGER,
      hidden INTEGER,
      url TEXT,
      conference_url TEXT
    );
    CREATE TABLE Participant (
      ROWID INTEGER PRIMARY KEY,
      owner_id INTEGER,
      email TEXT,
      status INTEGER,
      is_self INTEGER
    );
    CREATE TABLE OccurrenceCache (
      event_id INTEGER,
      occurrence_date REAL,
      occurrence_start_date REAL,
      occurrence_end_date REAL
    );
    INSERT INTO Store VALUES (1, 'iCloud', 1, 0);
    INSERT INTO Calendar VALUES (1, 'Work', 1);
    INSERT INTO Calendar VALUES (2, 'US Holidays', 1);
  `);
  db.close();
  return dbPath;
}

describe("calendar reader selection", () => {
  it("selects an active meeting with a Meet link and skips all-day, holiday, cancelled, and declined events", () => {
    const dbPath = createModernDb();
    const now = Date.parse("2026-12-26T15:00:00Z");
    const db = new DatabaseSync(dbPath);

    const insert = db.prepare(`
      INSERT INTO CalendarItem
      (ROWID, summary, description, start_date, end_date, all_day, calendar_id, location_id, status, hidden, url, conference_url)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    `);

    insert.run(1, "Standup", "https://meet.google.com/abc-defg-hij", apple(now - 10 * 60_000), apple(now + 20 * 60_000), 0, 1, null, 1, 0, "", "");
    insert.run(2, "All day offsite", "https://meet.google.com/all-dayyy-xxx", apple(now - 60_000), apple(now + 60_000), 1, 1, null, 1, 0, "", "");
    insert.run(3, "Holiday", "https://meet.google.com/holiday-aaaa-bbb", apple(now - 60_000), apple(now + 60_000), 0, 2, null, 1, 0, "", "");
    insert.run(4, "Cancelled sync", "https://meet.google.com/cancel-aaaa-bbb", apple(now - 60_000), apple(now + 60_000), 0, 1, null, 2, 0, "", "");
    insert.run(5, "Declined sync", "https://meet.google.com/declin-aaaa-bbb", apple(now - 60_000), apple(now + 60_000), 0, 1, null, 1, 0, "", "");
    db.prepare("INSERT INTO Participant (owner_id, email, status, is_self) VALUES (5, 'david@example.com', 2, 1)").run();
    db.close();

    const result = readCalendarEvents(dbPath, now, 15);
    expect(result.ok).toBe(true);
    const meeting = selectJoinableMeeting(result.events, now, 15);
    expect(meeting?.title).toBe("Standup");
    expect(meeting?.url).toBe("https://meet.google.com/abc-defg-hij");
  });

  it("selects a meeting starting within the lookahead window", () => {
    const dbPath = createModernDb();
    const now = Date.parse("2026-12-26T15:00:00Z");
    const db = new DatabaseSync(dbPath);
    db.prepare(`
      INSERT INTO CalendarItem
      (ROWID, summary, description, start_date, end_date, all_day, calendar_id, location_id, status, hidden, url, conference_url)
      VALUES (9, 'Soon', '', ?, ?, 0, 1, NULL, 1, 0, '', 'https://zoom.us/j/555')
    `).run(apple(now + 10 * 60_000), apple(now + 40 * 60_000));
    db.close();

    const result = readCalendarEvents(dbPath, now, 15);
    const meeting = selectJoinableMeeting(result.events, now, 15);
    expect(meeting?.provider).toBe("zoom");
    expect(meeting?.title).toBe("Soon");
  });
});
