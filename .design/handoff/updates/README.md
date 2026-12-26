# Design updates
Designs that are ready to build. Product facts are in [the canvas map](../switchy/README.md).

## How updates arrive
Each sync is a design-only pull request. It adds one folder per app section and a row in the table below. Nothing in a sync changes the app. Folders in one sync cover different screens, so they can be built in parallel.

## Folder layout
| File | What it is |
|---|---|
| `prompt.md` | The spec. Start here; it stands alone |
| `changes.md` | Numbered changes, oldest first |
| `backend.md` | Shared protocol and daemon work, only in a sync's first folder |
| `shots.json` | Each board, and the sample state behind each picture on it |
| `fixtures.json` | The sample data shown |
| `previews/` | One picture per board |
| `boards/` | The boards themselves, runnable from a static server |
| `assets/` | Finished files to copy into the app |

## How to build
1. Read `prompt.md`, then `backend.md` if it is linked.
2. Set the row to 🟡 In progress.
3. Build it, add the test IDs, and compare with `previews/`.
4. Fill in Status, Done, Commit / PR and Dev notes. Write down anything built differently, and why.

Design owns Update, What, Canvas and Design notes. Developers own the other columns. Never delete or reorder rows.

**Status:** ⬜ To do · 🟡 In progress · ◐ Partly done · ✅ Done · ⏭ Superseded · ❔ Not checked

## Updates
| Update | What | Canvas | Status | Done | Commit / PR | Design notes | Dev notes |
|---|---|---|---|---|---|---|---|
| 2026-12-25-01 | [Browser extension: toolbar icon and popup](2026-12-25-01-browser-extension/prompt.md) | [Switchy](https://claude.ai/artifact/Swnrx7hfjt6NWgQjmHddeW) | ✅ Done | 2026-12-25 | `cursor/switchy-design-extension-0d76` | Sync 25 Dec #1 · C1 toolbar icon, C2 popup shell, C3 call card, C4 empty and offline, C5 name · Backend: B4, described with B1-B6 in this folder · Depends on: none · Replaces: none | Implemented B4 and the TypeScript popup; verified in Chromium on Linux. Dia unavailable here. Rejected tokens show the suggested "Token rejected" footer. |
| 2026-12-25-02 | [Menu bar app: popover and Settings](2026-12-25-02-menu-bar-app/prompt.md) | [Switchy](https://claude.ai/artifact/Swnrx7hfjt6NWgQjmHddeW) | ◐ Partly done | 2026-12-25 | `cursor/switchy-design-menubar-0d76` | Sync 25 Dec #1 · C1 icons, C2 popover, C3 call apps, C4 Settings, C5 default call app, C6 iPhone calls, C7 not running · Backend: B1, B2, B3, B5 · Depends on: none · Replaces: none | Implemented in the native SwiftUI menu bar app. Linux VM has no Swift compiler or macOS runtime; native build and visual comparison remain unverified. |
| 2026-12-25-03 | [Stream Deck plugin: final key art](2026-12-25-03-stream-deck-plugin/prompt.md) | [Switchy](https://claude.ai/artifact/Swnrx7hfjt6NWgQjmHddeW) | ✅ Done | 2026-12-25 | cursor/switchy-design-streamdeck-0d76 | Sync 25 Dec #1 · C1 key art, C2 answer by app, C3 start, C4 offline, C5 plugin icons · Backend: B1, B6 · Depends on: B1 · Replaces: none | Final key art, per-app Answer and Start keys, offline keys, and plugin icons implemented with empty Stream Deck titles. Both design shots compared locally. No physical Stream Deck available; readability of Muted and Off on a real Stream Deck+ remains to be checked. |
