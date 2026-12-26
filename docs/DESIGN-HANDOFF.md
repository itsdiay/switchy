# Design handoff

Claude Design can replace the placeholder art without touching control logic.

## Stream Deck keys (144×144)

Drop final files into `assets/icons/svg/` and `assets/icons/png/` using these names, then run `npm run icons` or copy them into `streamdeck-plugin/com.switchy.controls.sdPlugin/imgs/actions/`.

| File | Key state |
| --- | --- |
| `mic-unmuted` | Mic live |
| `mic-muted` | Call mic muted, red |
| `mic-system-muted` | System mic muted, amber, SYS badge |
| `camera-on` | Camera on |
| `camera-off` | Camera off, red |
| `camera-idle` | No active call, dimmed |
| `call-join` | Join Meeting |
| `call-answer` | Answer, green |
| `call-leave` | Leave, red |

Keep SVG as the source of truth. The plugin loads SVG at runtime through `setImage`.

## Menu bar

The SwiftUI popover is 340px wide and uses native dark HUD vibrancy and SF Pro. Its main view contains the header, call status, Call / Mic / Camera controls, call context, and integration health. Settings slides in from the header button. Colors and shared components are in `macos-app/Sources/SwitchyMenuBar/DesignComponents.swift`.

### App icons

The status pill, Start and Answer controls, and Settings show the relevant app's icon. Installed apps use their macOS icons; Google Meet and apps that are not installed use bundled icons from the design.

| App | Setting | Surfaces |
| --- | --- | --- |
| Meet | `sources.meet` | Google Meet in Dia |
| Zoom | `sources.zoom` | Zoom desktop and Zoom Web |
| Slack | `sources.slack` | Slack huddles |
| FaceTime | `sources.facetime` | FaceTime and iPhone Continuity calls |
| Discord | `sources.discord` | Discord desktop |
| Telegram | `sources.telegram` | Telegram desktop |
| WhatsApp | `sources.whatsapp` | WhatsApp desktop |
| Teams | `sources.teams` | Microsoft Teams desktop and Teams Web |

The status pill uses the same app names: Google Meet, Zoom, Slack huddle, FaceTime, Discord, Telegram, WhatsApp, Microsoft Teams. iPhone calls are labeled "iPhone call".

### Settings

- Per-app enable/disable toggles for Meet, Zoom, Teams, Slack, FaceTime, Discord, Telegram, and WhatsApp
- System mic fallback and Show Join before a meeting toggles
- **Default call app** picker, listing only enabled apps
- Calendar lookahead choices: 5, 10, 15, or 30 minutes
- Test key states: Start, Join, Incoming, In call

When Smart Call is idle and Calendar has no joinable meeting, Switchy starts the selected Default call app.

## Preview

Choose a tab under **Test key states** in Settings to show that state on the Stream Deck. Press **Incoming** again to cycle through the apps. Testing ends when Settings or the popover closes.
