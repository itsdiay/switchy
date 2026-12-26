# Menu bar app: popover and Settings
Update: 2026-12-25-02-menu-bar-app
Sync: Sync 25 Dec #1
Section: menu-bar-app · pages: popover, Settings
Canvas: [Switchy](https://claude.ai/artifact/Swnrx7hfjt6NWgQjmHddeW) · page Design
Changes: C1-C7 (see changes.md)
Backend: see [2026-12-25-01-browser-extension/backend.md](../2026-12-25-01-browser-extension/backend.md)
Depends on: none
Replaces: the placeholder look in the app today

The app has the right data and controls in one plain scrolling view. This gives it the final look and moves Settings to its own view.

To open a board, serve `boards/` with any static server and load the file. Boards run on their own; Inter comes from Google Fonts and falls back to the system font.

## What changed
- **C1 Icons:** a new app icon and a one-color menu bar icon.
- **C2 Popover:** new layout for the header, status pill, three controls, context line and health rows.
- **C3 Eight call apps:** each app's logo marks its calls. The row of eight text badges goes.
- **C4 Settings view:** opens from the header and slides in place of the main view.
- **C5 Default call app:** a pop-up button with logos, and a Start control when nothing is on.
- **C6 iPhone calls:** named as such, with the camera unavailable.
- **C7 Not running:** one clear state when the daemon can't be reached.

## Spec

### Look
- 340 px wide, 12 px padding, 22 px corners, dark, macOS vibrancy (HUD-style material) with a 0.5 px light inner edge. SF Pro, 13 px.
- The boards use Inter and a CSS blur to stand in for SF Pro and vibrancy. Use the native ones.
- Red and green stay small: a colored circle behind the glyph, never a filled control.

| Use | Color |
|---|---|
| Leave circle / glyph | `#C8454B` / white |
| Muted or Off circle / glyph | `rgba(240,110,115,0.24)` / `#FF9497` |
| Answer badge / glyph | `#3FA864` / `#06200F` |
| Join glyph, Start badge | `#4DA8FF` |
| System muted glyph / text | `#FFB224` / `#FFC75C` |
| Status dots | good `#30D158`, waiting `#FFB224`, problem `#FF5A5F`, unknown `#77777F` |
| Controls / pill fill | white at 9% / 8% |
| Secondary text | `rgba(235,235,245,0.7)` |

### Menu bar item (C1)
- `assets/app/menu-bar-template` as a template image. When the mic is muted, show a slashed mic to its left: `#F0878B` in a call, `#FFB224` for the system mic.

### Main view (C2)
1. **Header:** mark 22 px, "Switchy" 15 px semibold, Settings button 32 px.
2. **Status pill**, 40 px, full width: "No active call", "Incoming call" + app, or "In call" + app + running time. The app's logo sits at the left at 24 px. An incoming call pulses softly around it; no pulse with Reduce Motion.
3. **Controls:** three equal 92 px tiles in the order Call, Mic, Camera, matching the keys.
4. **Context line:** meeting or caller on the left, time on the right.
5. **Health:** Stream Deck plugin, Browser extension, Calendar, Accessibility. A missing permission shows a "Needs permission" button that opens the right System Settings page. Calendar needs Full Disk Access.

| Call tile | When | Text below |
|---|---|---|
| Join | Meeting inside the lookahead window | "in 8 min" |
| Start | Nothing on and no meeting | Default app's name |
| Answer | Incoming | App name |
| Leave | In a call | meeting, huddle or call |

- Camera is dimmed and disabled with no call, while ringing, and on iPhone calls: "Unavailable".
- Browser extension reads "Meet tab", "Zoom tab" or "Teams tab" during a web call, else "Waiting for call".

### Call apps (C3)
Google Meet, Zoom, Microsoft Teams, Slack, FaceTime, Discord, Telegram, WhatsApp. For an installed app use its real icon: `NSWorkspace.shared.icon(forFile:)`. Google Meet has no Mac app, so bundle its icon. The single-color logos on the boards are the fallback.

### Settings (C4, C5)
- Back button and title. Then the nine sources in the order shown, each with a switch. Notes in small text: Meet "Web", Zoom and Teams "Desktop and web", FaceTime "and iPhone calls".
- **Default call app:** pop-up button with the eight apps. Apps that are switched off are left out. Switching off the current default moves it to the first app still on.
- **Show Join before a meeting:** its switch is today's `sources.calendar`. Below it 5, 10, 15 or 30 minutes, default 15, replacing the 1 to 60 stepper. If a saved value is not one of the four, highlight none and keep it until the user picks. Dimmed when the switch is off.
- **Test key states:** Start, Join, Incoming, In call, with the three keys below. Choosing a tab shows it on the real Stream Deck too. Pressing Incoming again steps through the apps. Testing ends when Settings or the popover closes.
- Full height is about 710 px. Scroll only when the screen is too short.

### Not running (C7)
Amber dot, "Switchy isn’t running", the disconnected mark, all three controls disabled as "Offline", "Trying to reconnect", and health rows "Unknown". Recovers by itself.

## Do
- [ ] Rebuild `PopoverView.swift` as a main view and a Settings view
- [ ] Replace the SF Symbol in `SwitchyMenuBarApp.swift` and add the app icon
- [ ] Remove the app badge row, the stepper and the preview scene picker
- [ ] Use B1, B2, B3 and B5 from backend.md
- [ ] Set the test IDs as `accessibilityIdentifier`
- [ ] Check VoiceOver names, keyboard use, Reduce Motion and Increase Contrast

## Screens
| Board | Preview | Where | Theme |
|---|---|---|---|
| [Main](boards/Main.dc.html) | [Popover and Stream Deck+, clickable](previews/Main.webp) | menu bar popover | Dark |
| [PopoverStates](boards/PopoverStates.dc.html) | [Popover states](previews/PopoverStates.webp) | menu bar popover | Dark |
| [IncomingByApp](boards/IncomingByApp.dc.html) | [Incoming call, by app](previews/IncomingByApp.webp) | menu bar popover | Dark |
| [SettingsStates](boards/SettingsStates.dc.html) | [Settings and default call app](previews/SettingsStates.webp) | menu bar popover, Settings | Dark |

`Main` also shows a Stream Deck+. Only its popover side belongs to this folder.

## Test IDs
| Id | Element |
|---|---|
| `call-status` | Status pill |
| `control-call`, `control-mic`, `control-cam` | Control tiles |
| `open-settings`, `settings-back` | Settings and Back |
| `fix-calendar`, `fix-accessibility` | Needs permission buttons |
| `source-<app>`, `source-sys`, `source-calendar` | Source switches |
| `default-call-app`, `default-call-app-<app>` | Default app button and its items |
| `lookahead-5`, `-10`, `-15`, `-30` | Minutes |
| `test-start`, `test-idle`, `test-incoming`, `test-active` | Test tabs. `test-idle` is Join |

## Not decided yet
- Only Google Meet and Zoom start a call directly (`core/src/launch/default-call.ts`). The other six just open the app, while the control still says "Start". It may read better as "Open" for those.
- Google Meet is drawn with an Answer state, but nothing in the app can detect a ringing Meet call.
