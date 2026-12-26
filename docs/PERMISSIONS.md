# macOS permissions

Switchy stays on-device, but macOS still gates the local APIs it uses.

| Permission | Why |
| --- | --- |
| Accessibility | Read FaceTime, Slack, Zoom, Discord, Telegram, WhatsApp, Teams, CallServices, and Notification Center buttons and press Accept, Join, Mute, Camera, Leave |
| Full Disk Access | Read `~/Library/Group Containers/group.com.apple.calendar/Calendar.sqlitedb` |
| Automation (optional fallback) | AppleScript system mic mute if the CoreAudio helper is unavailable |

Switchy does not request Microphone or Camera capture. It only toggles mute/camera controls that already exist in the call apps or CoreAudio.

If Calendar access is denied, Join Meeting falls back to the configured Default Call App. The default is Google Meet at `https://meet.google.com/new` in Dia.

The Switchy Setup Checklist checks these permissions live. Calendar join still reads `Calendar.sqlitedb` from the local daemon, so Full Disk Access has to be granted to the `node` binary that runs that service. A native Calendar prompt for `Switchy.app` would not give the daemon access to that file.
