# macOS permissions

Switchy stays on-device, but macOS still gates the local APIs it uses.

| Permission | Why |
| --- | --- |
| Accessibility | Read FaceTime, Slack, Zoom, Discord, Telegram, WhatsApp, Teams, CallServices, and Notification Center buttons and press Accept, Join, Mute, Camera, Leave |
| Calendar (full access) | Read upcoming events so Smart Call can join the next meeting |
| Automation (optional fallback) | AppleScript system mic mute if the CoreAudio helper is unavailable |

Switchy does not request Microphone or Camera capture. It only toggles mute/camera controls that already exist in the call apps or CoreAudio.

If Calendar access is denied, Join Meeting falls back to the configured Default Call App. The default is Google Meet at `https://meet.google.com/new` in Dia.

Both permissions belong to `Switchy.app`, and setup checks them live:

- **Calendar:** the app reads events with EventKit and sends them to the background service over the local socket (`calendar.state`). The service keeps the last events after the app quits. After a restart of the Mac or the service, open the app once so Join knows your meetings.
- **Accessibility:** the app runs `SwitchyWatcher` itself, so macOS asks for and lists "Switchy". The background service also runs one, for when the app is closed. Only one of the two presses buttons: the app's, unless only the service's has permission.

Macs that already gave `node` Full Disk Access keep working. The service still reads `Calendar.sqlitedb` when the app has not sent any events. New setups never ask for Full Disk Access.
