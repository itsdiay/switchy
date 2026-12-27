# macOS permissions

Switchy stays on-device, but macOS still gates the local APIs it uses.

| Permission | Why |
| --- | --- |
| Accessibility | Read FaceTime, Slack, Zoom, Discord, Telegram, WhatsApp, Teams, CallServices, and Notification Center buttons and press Accept, Join, Mute, Camera, Leave |
| Calendar (full access) | Read upcoming events so Smart Call can join the next meeting |
| Automation (optional fallback) | AppleScript system mic mute if the CoreAudio helper is unavailable |

Switchy does not request Microphone or Camera capture. It only toggles mute/camera controls that already exist in the call apps or CoreAudio.

If Calendar access is denied, Join Meeting falls back to the configured Default Call App. The default is Google Meet at `https://meet.google.com/new` in Dia.

Setup checks both permissions live:

- **Calendar** belongs to `Switchy.app`. It reads events with EventKit, through the normal macOS Allow message, and saves them to `calendar-events.json` for the background service. The service uses that file for 10 minutes after the last update, so keep Switchy open for Join to know your meetings.
- **Accessibility** belongs to the helper, listed as `SwitchyWatcher`. The app checks through `launchd`, so macOS judges the helper itself and not the app that started it. Switchy never triggers the macOS message: the check makes macOS list the helper, and setup opens that list. The helper also detaches from `node` when the background service starts it, so the same permission counts there.

Macs that already gave `node` Full Disk Access keep working: the service reads `Calendar.sqlitedb` when that file is missing or too old. New setups never ask for Full Disk Access.
