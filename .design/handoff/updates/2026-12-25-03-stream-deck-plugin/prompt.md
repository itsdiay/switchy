# Stream Deck plugin: final key art
Update: 2026-12-25-03-stream-deck-plugin
Sync: Sync 25 Dec #1
Section: stream-deck-plugin · pages: the three keys, plugin list icons
Canvas: [Switchy](https://claude.ai/artifact/Swnrx7hfjt6NWgQjmHddeW) · page Design
Changes: C1-C5 (see changes.md)
Backend: see [2026-12-25-01-browser-extension/backend.md](../2026-12-25-01-browser-extension/backend.md)
Depends on: 2026-12-25-02 only for the shared Start state (B1)
Replaces: the placeholder look in the app today

The plugin already draws each key from an SVG named after its state. This replaces the placeholder art and adds keys per calling app.

To open a board, serve `boards/` with any static server and load the file. Boards run on their own; Inter comes from Google Fonts and falls back to the system font.

## What changed
- **C1 Final art** for the mic, camera, join and leave keys.
- **C2 Answer shows the calling app:** its logo is the main thing on the key, with a small green phone.
- **C3 Start:** the default app's logo with a blue plus, when there is no call or meeting.
- **C4 Offline keys** in the same style.
- **C5 Plugin icons:** plugin, category and action list, named Switchy.

## Spec

### Files
Everything is in `assets/`, as SVG and PNG. The names that exist in the repo today are unchanged, so those files replace the placeholders one for one.

| Key | State | File |
|---|---|---|
| Mute Mic | unmuted, muted, system-muted | `mic-unmuted`, `mic-muted`, `mic-system-muted` |
| Smart Call | join, leave | `call-join`, `call-leave` |
| Smart Call | answer | `call-answer-<app>`, new, one per app |
| Smart Call | start | `call-start-<app>`, new, one per app |
| Camera | on, off, idle | `camera-on`, `camera-off`, `camera-idle` |
| All | no connection | `mic-offline`, `call-offline`, `camera-offline` |

`<app>` is the id used in `protocol`: `facetime`, `meet`, `zoom`, `teams`, `slack`, `discord`, `telegram`, `whatsapp`. iPhone calls use `facetime`.

- `call-answer` on its own is no longer used. Pick the file from `snapshot.incoming.app`, or `settings.defaultCallApp` for start.
- Corners are square because the hardware rounds them.
- **The label is part of the art**, as outlines. Send an empty title (`setTitle("")`), or the words appear twice. `keyTitles()` is then only needed for accessibility or can go.
- To use an app's real Mac icon instead of the single-color logo, stack `layers/answer-1-base`, the icon at 68 x 68 px (x 38, y 15, corners clipped to 16 px), then `layers/answer-2-badge`. The same goes for `start`.

### Look
- Key `#1D1D20`; inactive and offline keys `#0E0E10`. Labels are Inter Semibold, 23 px.
- Leave is a solid `#C8454B` circle; Muted and Off are dim `#4A2528` circles with `#FF9497` glyphs. Keep that difference: it is how you find Leave quickly.
- System muted is amber `#FFB224` with a "SYS" tag. Camera with no call is dimmed.

### Order
Bottom row: Smart Call, Mute Mic, Camera. The top row on the board (Messages, Slack, Mail, Contacts) belongs to the user and is not part of the plugin.

### Plugin icons (C5)
In `assets/plugin/`, each with @2x: `plugin-icon` 256 px (manifest `Icon`, today `marketplace`), `category-icon` 28 px, and `mute-mic-icon`, `smart-call-icon`, `camera-icon` 20 px for the action list. The list icons are white on transparent.

## Do
- [ ] Fix the icon script first, or the build overwrites the art (backend.md, B6)
- [ ] Copy the art into `assets/icons/` and the plugin's `imgs/`
- [ ] Choose the answer and start file by app in `render.ts` and `keys.ts`
- [ ] Clear the key titles
- [ ] Update the icon paths in `manifest.json` if names change
- [ ] Look at Muted and Off on a real Stream Deck+ from your chair

## Screens
| Board | Preview | Where | Theme |
|---|---|---|---|
| [Keys](boards/Keys.dc.html) | [All key states, 144 px](previews/Keys.webp) | Stream Deck keys | Dark |
| [CommsPage](boards/CommsPage.dc.html) | [Comms page](previews/CommsPage.webp) | Stream Deck+ page | Dark |

## Test IDs
None: the keys are images. On the board the keys are `deck-call`, `deck-mic` and `deck-cam`.

## Not decided yet
- Whether Muted is easy enough to read on the real device. The circle and glyph can grow without a stronger color.
- "Start" or "Open" for apps that only open (see 2026-12-25-02).
- The touch strip and dials are left empty.
