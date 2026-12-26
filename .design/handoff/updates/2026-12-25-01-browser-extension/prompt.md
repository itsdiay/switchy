# Browser extension: toolbar icon and popup
Update: 2026-12-25-01-browser-extension
Sync: Sync 25 Dec #1
Section: browser-extension · pages: toolbar icon, popup
Canvas: [Switchy](https://claude.ai/artifact/Swnrx7hfjt6NWgQjmHddeW) · page Browser extension
Changes: C1-C5 (see changes.md)
Backend: see [2026-12-25-01-browser-extension/backend.md](../2026-12-25-01-browser-extension/backend.md)
Depends on: none
Replaces: the placeholder look in the app today

The extension already detects calls and talks to the local bridge. Its popup is a line of text and its icon never changes. This gives it a real popup and an icon that shows its state.

To open a board, serve `boards/` with any static server and load the file. Boards run on their own; Inter comes from Google Fonts and falls back to the system font.

## What changed
- **C1 Toolbar icon:** a toggle-switch mark with three states: connected, in a call, disconnected.
- **C2 Popup shell:** 280 px dark popup with the Switchy mark, a connection pill, and a footer.
- **C3 Call card:** the open browser call with Mic, Camera and Bring tab to front.
- **C4 Empty and offline states:** no call, app not running, reconnecting.
- **C5 Name:** the user-facing name becomes "Switchy" (today "Switchy Call Bridge").

## Spec

### Toolbar icon (C1)
| State | When | Files |
|---|---|---|
| Connected | Socket open and authenticated, no call | `connected-*` |
| In a call | Same, and a web call has `inCall: true` | `in-call-*` |
| Disconnected | No authenticated socket | `disconnected-*` |

- Files are in `assets/icons/`. Use the 16, 24 and 32 px files for the toolbar: they are a simpler drawing made for small sizes. 48 and 128 px are for the extensions page.
- The state shows twice: the switch slides off when disconnected, and the dot is green in a call, amber when disconnected. Do not use color alone.
- Set `connected-*` as the manifest icons and swap at runtime with `chrome.action.setIcon`. Set it again when the service worker wakes.
- Tooltip: "Switchy, connected", "Switchy, call active", "Switchy, disconnected".

### Popup shell (C2)
- 280 px wide, 12 px padding, 12 px between blocks, background `#1F2023`. Text 13/18, system font.
- Header, 24 px: mark 22 px, "Switchy" at weight 600, connection pill on the right (22 px high, 11 px text, 6 px dot).
- Pill: green dot "Connected to Switchy", amber dot "Switchy app not running", amber dot "Connecting".
- Footer: `Port 17890 · Token accepted` at 11 px, 70% white, and a 26 px **Reconnect** button. Read the port from the session response, never hardcode it. Other values: `No answer`, `Trying`.
- Never show the token itself.

### Call card (C3)
- Shown whenever a supported call is open in **any** tab, not only the current one. Otherwise Bring tab to front would have no use.
- App icon 32 px, call title (one line, cut with an ellipsis), app name below ("Google Meet", "Zoom Web", "Teams Web"), running time on the right in tabular figures.
- Mic and Camera: two equal 48 px buttons with the current state below the name. On: white glyph, no circle, "On". Off: glyph `#FF9497` on a 30 px circle of `rgba(240,110,115,0.24)`, "Muted" or "Off".
- **Bring tab to front:** 34 px, full width. Activates the tab and focuses its window. When the call tab is already in front: disabled, no fill, "Call tab is in front".
- With several calls open, show the one the extension already picks (`pickBestState`).

### Empty and offline (C4)
A 118 px block replaces the card.

| State | Title | Text | Reconnect button |
|---|---|---|---|
| No call | No browser call active | Open Meet, Zoom or Teams in a tab. | Gray |
| Not running | Switchy isn’t open | Open it on this Mac, then reconnect. | Blue `#0A6CDB` |
| Reconnecting | Looking for Switchy | This takes a second. | Gray |

Reconnect tries straight away instead of waiting for the 30-second alarm. If it fails, go back to "Not running".

## Do
- [ ] Rebuild `extension/popup.html` and `popup.js` to the spec
- [ ] Let the popup read state and send actions through `background.ts` (backend.md, B4)
- [ ] Switch the toolbar icon with the state, and copy the icons in
- [ ] Rename the user-facing name and tooltip in `manifest.json`
- [ ] Add the test IDs below
- [ ] Check at 16 px on a light and a dark toolbar, in Dia and one other Chromium browser

## Screens
| Board | Preview | Where | Theme |
|---|---|---|---|
| [ExtLive](boards/ExtLive.dc.html) | [Extension in the browser, clickable](previews/ExtLive.webp) | extension popup | Dark |
| [ExtStates](boards/ExtStates.dc.html) | [Popup states](previews/ExtStates.webp) | extension popup | Dark |
| [SwitchyIcon](boards/SwitchyIcon.dc.html) | [Switchy icon and toolbar states](previews/SwitchyIcon.webp) | extension toolbar | Dark |

## Test IDs
| Id | Element |
|---|---|
| `ext-status` | Connection pill |
| `ext-mic`, `ext-cam` | Mic and Camera buttons |
| `ext-front` | Bring tab to front |
| `ext-reconnect` | Reconnect |
| `ext-toolbar-icon` | Only on the board, standing in for the browser's own button |

## Not decided yet
- What the footer says when the bridge refuses the token. Suggested: "Token rejected", with the not-running block.
