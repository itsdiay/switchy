# Canvas map: Switchy
Facts for keeping the designs and this repo in step.

| Fact | Value |
|---|---|
| Canvas | [Switchy](https://claude.ai/artifact/Swnrx7hfjt6NWgQjmHddeW), slug `d21ae49f-4957-40b6-b83a-25eba03534af` |
| Repo | `itsdiay/switchy`, default branch `main`, public |
| Handoff folder | `.design/handoff/updates/` |
| How it is built | Hand-edited boards (`.dc.html`) with shared components |
| Themes | Dark only |
| Sizes | Popover 340 px wide, extension popup 280 px wide, keys 144 x 144 px. No phone or web page layouts |
| Role | `user` |
| Time zone | America/Los_Angeles |
| Sample data | Invented names and meetings only |

## Sections
| Section | Covers | Canvas page | Boards |
|---|---|---|---|
| `browser-extension` | Toolbar icon, popup | Browser extension | ExtLive, ExtStates, SwitchyIcon |
| `menu-bar-app` | Popover, Settings, menu bar and app icon | Design | Main, PopoverStates, IncomingByApp, SettingsStates |
| `stream-deck-plugin` | Keys, plugin icons | Design | Keys, CommsPage |

Shared components are on the Components page: Popover, Deck, Key, ExtPopup, Mark, AppIcon.
**Color options** is an exploration. Option 3, the small colored circle, was chosen. Never sync that page.

## Rules
- Red and green stay small and quiet: a circle behind the glyph, not a filled button.
- An incoming call shows the calling app's own logo as the main thing.
- Interface icons come from the Central icon set, and only the ones used are included. App logos come from Simple Icons and belong to their owners; FaceTime is a plain camera glyph.
- The product name is "Switchy" everywhere a user can see it.

## Names
| On screen | In code |
|---|---|
| Show Join before a meeting (switch) | `sources.calendar` |
| Minutes below it | `calendarLookaheadMinutes` |
| Default call app | `defaultCallApp` |
| Test key states | `previewKeyStates`, `previewScene` |
| Off (camera) | `camera-off` |
| SYS | `system-muted` |
