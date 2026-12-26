import { existsSync, readFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import {
  APPLE_EPOCH_OFFSET_SECONDS,
  type MeetingCandidate,
} from "@switchy/protocol";
import { calendarCachePath, calendarDbPath } from "../paths";
import { pickBestMeetingLink } from "./extract";

export interface CalendarEventRow {
  id: string;
  title: string;
  startMs: number;
  endMs: number;
  allDay: boolean;
  cancelled: boolean;
  declined: boolean;
  calendar: string;
  location: string;
  notes: string;
  url: string;
  conferenceUrl: string;
}

export interface CalendarReadResult {
  ok: boolean;
  events: CalendarEventRow[];
  error?: string;
}

const HOLIDAY_CALENDAR = /holiday|birthday/i;

function appleToUnixMs(value: number): number {
  return Math.round((value + APPLE_EPOCH_OFFSET_SECONDS) * 1000);
}

function unixMsToApple(ms: number): number {
  return ms / 1000 - APPLE_EPOCH_OFFSET_SECONDS;
}

function tableNames(db: DatabaseSync): Set<string> {
  const rows = db.prepare("SELECT name FROM sqlite_master WHERE type = 'table'").all() as Array<{
    name: string;
  }>;
  return new Set(rows.map((row) => row.name));
}

function detectSchema(db: DatabaseSync): "modern" | "legacy" | "unknown" {
  const tables = tableNames(db);
  if (tables.has("CalendarItem")) return "modern";
  if (tables.has("ZCALENDARITEM")) return "legacy";
  return "unknown";
}

function readModern(db: DatabaseSync, nowMs: number, lookaheadMinutes: number): CalendarEventRow[] {
  const windowStart = unixMsToApple(nowMs - 12 * 60 * 60 * 1000);
  const windowEnd = unixMsToApple(nowMs + lookaheadMinutes * 60 * 1000);
  const tables = tableNames(db);
  const hasOccurrence = tables.has("OccurrenceCache");
  const hasParticipant = tables.has("Participant");
  const hasLocation = tables.has("Location");
  const hasStore = tables.has("Store");

  const occurrenceJoin = hasOccurrence
    ? `LEFT JOIN OccurrenceCache oc ON oc.event_id = ci.ROWID`
    : "";
  const startExpr = hasOccurrence
    ? "COALESCE(oc.occurrence_start_date, oc.occurrence_date, ci.start_date)"
    : "ci.start_date";
  const endExpr = hasOccurrence
    ? "COALESCE(oc.occurrence_end_date, ci.end_date)"
    : "ci.end_date";
  const locationJoin = hasLocation ? "LEFT JOIN Location l ON ci.location_id = l.ROWID" : "";
  const locationExpr = hasLocation ? "COALESCE(l.title, '')" : "''";
  const storeJoin = hasStore ? "LEFT JOIN Store s ON c.store_id = s.ROWID" : "";
  const storeFilter = hasStore ? "AND COALESCE(s.type, 0) != 5 AND COALESCE(s.disabled, 0) = 0" : "";
  const declinedExpr = hasParticipant
    ? `EXISTS (
         SELECT 1 FROM Participant p
         WHERE p.owner_id = ci.ROWID
           AND COALESCE(p.is_self, 0) = 1
           AND COALESCE(p.status, 0) = 2
       )`
    : "0";

  const sql = `
    SELECT
      CAST(ci.ROWID AS TEXT) AS id,
      COALESCE(ci.summary, '') AS title,
      ${startExpr} AS start_apple,
      ${endExpr} AS end_apple,
      COALESCE(ci.all_day, 0) AS all_day,
      CASE WHEN COALESCE(ci.status, 0) = 2 THEN 1 ELSE 0 END AS cancelled,
      ${declinedExpr} AS declined,
      COALESCE(c.title, '') AS calendar,
      ${locationExpr} AS location,
      COALESCE(ci.description, '') AS notes,
      COALESCE(ci.url, '') AS url,
      COALESCE(ci.conference_url, '') AS conference_url
    FROM CalendarItem ci
    LEFT JOIN Calendar c ON ci.calendar_id = c.ROWID
    ${occurrenceJoin}
    ${locationJoin}
    ${storeJoin}
    WHERE COALESCE(ci.hidden, 0) = 0
      ${storeFilter}
      AND ${startExpr} <= ?
      AND ${endExpr} >= ?
  `;

  try {
    const rows = db.prepare(sql).all(windowEnd, windowStart) as Array<Record<string, unknown>>;
    return rows.map((row) => ({
      id: String(row.id ?? ""),
      title: String(row.title ?? ""),
      startMs: appleToUnixMs(Number(row.start_apple ?? 0)),
      endMs: appleToUnixMs(Number(row.end_apple ?? 0)),
      allDay: Number(row.all_day ?? 0) === 1,
      cancelled: Number(row.cancelled ?? 0) === 1,
      declined: Number(row.declined ?? 0) === 1,
      calendar: String(row.calendar ?? ""),
      location: String(row.location ?? ""),
      notes: String(row.notes ?? ""),
      url: String(row.url ?? ""),
      conferenceUrl: String(row.conference_url ?? ""),
    }));
  } catch (error) {
    // conference_url or is_self may be missing on some builds; retry a reduced query.
    const fallback = `
      SELECT
        CAST(ci.ROWID AS TEXT) AS id,
        COALESCE(ci.summary, '') AS title,
        ci.start_date AS start_apple,
        ci.end_date AS end_apple,
        COALESCE(ci.all_day, 0) AS all_day,
        CASE WHEN COALESCE(ci.status, 0) = 2 THEN 1 ELSE 0 END AS cancelled,
        0 AS declined,
        COALESCE(c.title, '') AS calendar,
        '' AS location,
        COALESCE(ci.description, '') AS notes,
        COALESCE(ci.url, '') AS url,
        '' AS conference_url
      FROM CalendarItem ci
      LEFT JOIN Calendar c ON ci.calendar_id = c.ROWID
      WHERE ci.start_date <= ? AND ci.end_date >= ?
    `;
    const rows = db.prepare(fallback).all(windowEnd, windowStart) as Array<Record<string, unknown>>;
    if (rows.length === 0 && error instanceof Error) {
      // Keep going with the reduced result set.
    }
    return rows.map((row) => ({
      id: String(row.id ?? ""),
      title: String(row.title ?? ""),
      startMs: appleToUnixMs(Number(row.start_apple ?? 0)),
      endMs: appleToUnixMs(Number(row.end_apple ?? 0)),
      allDay: Number(row.all_day ?? 0) === 1,
      cancelled: Number(row.cancelled ?? 0) === 1,
      declined: Number(row.declined ?? 0) === 1,
      calendar: String(row.calendar ?? ""),
      location: String(row.location ?? ""),
      notes: String(row.notes ?? ""),
      url: String(row.url ?? ""),
      conferenceUrl: String(row.conference_url ?? ""),
    }));
  }
}

function readLegacy(db: DatabaseSync, nowMs: number, lookaheadMinutes: number): CalendarEventRow[] {
  const windowStart = unixMsToApple(nowMs - 12 * 60 * 60 * 1000);
  const windowEnd = unixMsToApple(nowMs + lookaheadMinutes * 60 * 1000);
  const sql = `
    SELECT
      CAST(ci.Z_PK AS TEXT) AS id,
      COALESCE(ci.ZTITLE, '') AS title,
      ci.ZSTARTDATE AS start_apple,
      ci.ZENDDATE AS end_apple,
      COALESCE(ci.ZISALLDAY, ci.ZALLDAY, 0) AS all_day,
      CASE WHEN COALESCE(ci.ZSTATUS, 0) = 3 THEN 1 ELSE 0 END AS cancelled,
      0 AS declined,
      COALESCE(c.ZTITLE, '') AS calendar,
      COALESCE(ci.ZLOCATION, '') AS location,
      COALESCE(ci.ZNOTES, '') AS notes,
      COALESCE(ci.ZURL, '') AS url,
      '' AS conference_url
    FROM ZCALENDARITEM ci
    LEFT JOIN ZCALENDAR c ON ci.ZCALENDAR = c.Z_PK
    WHERE ci.ZSTARTDATE <= ? AND ci.ZENDDATE >= ?
  `;
  const rows = db.prepare(sql).all(windowEnd, windowStart) as Array<Record<string, unknown>>;
  return rows.map((row) => ({
    id: String(row.id ?? ""),
    title: String(row.title ?? ""),
    startMs: appleToUnixMs(Number(row.start_apple ?? 0)),
    endMs: appleToUnixMs(Number(row.end_apple ?? 0)),
    allDay: Number(row.all_day ?? 0) === 1,
    cancelled: Number(row.cancelled ?? 0) === 1,
    declined: Number(row.declined ?? 0) === 1,
    calendar: String(row.calendar ?? ""),
    location: String(row.location ?? ""),
    notes: String(row.notes ?? ""),
    url: String(row.url ?? ""),
    conferenceUrl: String(row.conference_url ?? ""),
  }));
}

export function readCalendarEvents(
  dbPath: string,
  nowMs: number,
  lookaheadMinutes: number,
): CalendarReadResult {
  if (!existsSync(dbPath)) {
    return { ok: false, events: [], error: `Calendar database not found at ${dbPath}` };
  }

  let db: DatabaseSync | undefined;
  try {
    db = new DatabaseSync(dbPath, { readOnly: true });
    const schema = detectSchema(db);
    if (schema === "unknown") {
      return { ok: false, events: [], error: "Unsupported Calendar.sqlitedb schema" };
    }
    const events = schema === "modern" ? readModern(db, nowMs, lookaheadMinutes) : readLegacy(db, nowMs, lookaheadMinutes);
    return { ok: true, events };
  } catch (error) {
    return {
      ok: false,
      events: [],
      error: error instanceof Error ? error.message : String(error),
    };
  } finally {
    db?.close();
  }
}

export function selectJoinableMeeting(
  events: CalendarEventRow[],
  nowMs: number,
  lookaheadMinutes: number,
): MeetingCandidate | null {
  const lookaheadMs = lookaheadMinutes * 60 * 1000;
  const eligible = events
    .filter((event) => !event.allDay)
    .filter((event) => !event.cancelled)
    .filter((event) => !event.declined)
    .filter((event) => !HOLIDAY_CALENDAR.test(event.calendar))
    .map((event) => {
      const link = pickBestMeetingLink(event.conferenceUrl, event.url, event.location, event.notes, event.title);
      return { event, link };
    })
    .filter((item) => item.link !== null);

  const active = eligible
    .filter(({ event }) => event.startMs <= nowMs && event.endMs >= nowMs)
    .sort((a, b) => b.event.startMs - a.event.startMs);

  const upcoming = eligible
    .filter(({ event }) => event.startMs > nowMs && event.startMs <= nowMs + lookaheadMs)
    .sort((a, b) => a.event.startMs - b.event.startMs);

  const chosen = active[0] ?? upcoming[0];
  if (!chosen || !chosen.link) return null;
  return {
    id: chosen.event.id,
    title: chosen.event.title || "Meeting",
    startMs: chosen.event.startMs,
    endMs: chosen.event.endMs,
    calendar: chosen.event.calendar,
    url: chosen.link.url,
    provider: chosen.link.provider,
  };
}

/** EventKit cache written by Switchy.app. Used first so Calendar works without Full Disk Access. */
export const CALENDAR_CACHE_MAX_AGE_MS = 10 * 60 * 1000;

export function readEventKitCache(
  cachePath: string,
  nowMs: number,
): CalendarReadResult | null {
  if (!existsSync(cachePath)) return null;
  try {
    const parsed = JSON.parse(readFileSync(cachePath, "utf8")) as {
      authorized?: boolean;
      updatedAt?: number;
      events?: Array<Partial<CalendarEventRow>>;
    };
    if (parsed.authorized !== true || !Array.isArray(parsed.events)) return null;
    const updatedAt = Number(parsed.updatedAt ?? 0);
    const age = nowMs - updatedAt;
    if (!Number.isFinite(updatedAt) || age > CALENDAR_CACHE_MAX_AGE_MS) {
      return null;
    }
    const events = parsed.events.map((event) => ({
      id: String(event.id ?? ""),
      title: String(event.title ?? ""),
      startMs: Number(event.startMs ?? 0),
      endMs: Number(event.endMs ?? 0),
      allDay: Boolean(event.allDay),
      cancelled: Boolean(event.cancelled),
      declined: Boolean(event.declined),
      calendar: String(event.calendar ?? ""),
      location: String(event.location ?? ""),
      notes: String(event.notes ?? ""),
      url: String(event.url ?? ""),
      conferenceUrl: String(event.conferenceUrl ?? ""),
    }));
    return { ok: true, events };
  } catch {
    return null;
  }
}

export function readNextMeeting(
  nowMs: number,
  lookaheadMinutes: number,
  dbPath?: string,
  cachePath = calendarCachePath(),
): { ok: boolean; meeting: MeetingCandidate | null; error?: string } {
  // An explicit database path (tests, overrides) skips the EventKit cache.
  const cached = dbPath === undefined ? readEventKitCache(cachePath, nowMs) : null;
  dbPath = dbPath ?? calendarDbPath();
  if (cached) {
    return {
      ok: true,
      meeting: selectJoinableMeeting(cached.events, nowMs, lookaheadMinutes),
    };
  }
  const result = readCalendarEvents(dbPath, nowMs, lookaheadMinutes);
  if (!result.ok) {
    return { ok: false, meeting: null, error: result.error };
  }
  return {
    ok: true,
    meeting: selectJoinableMeeting(result.events, nowMs, lookaheadMinutes),
  };
}
