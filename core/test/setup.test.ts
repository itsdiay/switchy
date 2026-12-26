import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { DatabaseSync } from "node:sqlite";
import { DEFAULT_SETTINGS } from "@switchy/protocol";
import { afterEach, describe, expect, it } from "vitest";
import { SwitchyBridge } from "../src/bridge";
import { MemoryMicController } from "../src/mic/controller";
import { MemoryNativeWatcher } from "../src/native/watcher";

function readableCalendarDb(): string {
  const dir = mkdtempSync(join(tmpdir(), "switchy-setup-"));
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
  `);
  db.close();
  return dbPath;
}

describe("setup health", () => {
  let bridge: SwitchyBridge | undefined;

  afterEach(async () => {
    await bridge?.stop();
    bridge = undefined;
  });

  it("reports Calendar access even when Calendar join is turned off", async () => {
    const port = 18100 + Math.floor(Math.random() * 400);
    bridge = new SwitchyBridge({
      token: "test-token",
      port,
      settings: {
        ...DEFAULT_SETTINGS,
        sources: { ...DEFAULT_SETTINGS.sources, calendar: false },
      },
      mic: new MemoryMicController(),
      watcher: new MemoryNativeWatcher(),
      calendarDbPath: readableCalendarDb(),
    });
    await bridge.start();
    expect(bridge.getSnapshot().health.calendar).toBe(true);
    expect(bridge.getSnapshot().nextMeeting).toBeNull();
  });

  it("exposes live setup paths and connection state", async () => {
    const port = 18600 + Math.floor(Math.random() * 400);
    bridge = new SwitchyBridge({
      token: "test-token",
      port,
      settings: { ...DEFAULT_SETTINGS, sources: { ...DEFAULT_SETTINGS.sources } },
      mic: new MemoryMicController(),
      watcher: new MemoryNativeWatcher(),
      calendarDbPath: join(mkdtempSync(join(tmpdir(), "switchy-missing-")), "missing.db"),
    });
    await bridge.start();
    const response = await fetch(`http://127.0.0.1:${port}/v1/setup`);
    expect(response.ok).toBe(true);
    const body = (await response.json()) as {
      nodePath: string;
      calendarOk: boolean;
      accessibility: boolean;
      extension: boolean;
      plugin: boolean;
    };
    expect(body.nodePath).toBe(process.execPath);
    expect(body.calendarOk).toBe(false);
    expect(body.extension).toBe(false);
    expect(body.plugin).toBe(false);
  });
});
