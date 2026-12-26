# Design handoff

Claude Design can replace the placeholder art without touching control logic.

## Stream Deck keys (144×144)

Drop final files into `assets/icons/svg/` and `assets/icons/png/` using these names, then run `pnpm run icons` or copy them into `streamdeck-plugin/com.switchy.controls.sdPlugin/imgs/actions/`.

| File | Key state |
| --- | --- |
| `mic-unmuted` | Mic live |
| `mic-muted` | Call mic muted, red |
| `mic-system-muted` | System mic muted, amber, SYS badge |
| `camera-on` | Camera on, or the next call starts as the app has it |
| `camera-off` | Camera off, or the next call starts with it off |
| `camera-idle` | iPhone call, no camera to control, dimmed |
| `call-join` | Join Meeting |
| `call-start-<app>` | Start, with the default call app |
| `call-answer-<app>` | Answer, with the calling app |
| `call-leave` | Leave, red |

The label is part of the art. The plugin sends an empty title and the manifest turns Stream Deck titles off, so the words never appear twice.

Keep SVG as the source of truth. The plugin loads SVG at runtime through `setImage`.

## Menu bar

The SwiftUI popover is intentionally plain: dark background, 340px width, status pill, app badges, three controls, health rows, settings. Swap colors in `macos-app/Sources/SwitchyMenuBar/PopoverView.swift` after the visual system is final.

### App badges

The popover shows a compact badge for every supported call app. An enabled source uses a brighter capsule; a disabled source is dimmed.

| Badge | Setting | Surfaces |
| --- | --- | --- |
| Meet | `sources.meet` | Google Meet in Dia |
| Zoom | `sources.zoom` | Zoom desktop and Zoom Web |
| Slack | `sources.slack` | Slack huddles |
| FaceTime | `sources.facetime` | FaceTime and iPhone Continuity calls |
| Discord | `sources.discord` | Discord desktop |
| Telegram | `sources.telegram` | Telegram desktop |
| WhatsApp | `sources.whatsapp` | WhatsApp desktop |
| Teams | `sources.teams` | Microsoft Teams desktop and Teams Web |

The status pill uses the same app names: Google Meet, Zoom, Slack, FaceTime, Discord, Telegram, WhatsApp, Microsoft Teams.

### Settings

- Per-app enable/disable toggles for Meet, Zoom, Slack, FaceTime, Discord, Telegram, WhatsApp, and Teams
- System mic fallback and Calendar join toggles
- **Default call app** picker: Google Meet (default), Zoom, FaceTime, Slack, Discord, Microsoft Teams, WhatsApp, Telegram
- Calendar lookahead stepper
- Test Key States preview

When Smart Call is idle and Calendar has no joinable meeting, Switchy launches the selected Default call app.

## Preview

Enable **Test Key States preview** in the menu bar popover to cycle Stream Deck art without a live call. Preview scenes include idle, Meet, FaceTime, Slack, Zoom, Discord, and Teams.
