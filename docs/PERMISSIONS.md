# macOS permissions

CallDeck stays on-device, but macOS still gates the local APIs it uses.

| Permission | Why |
| --- | --- |
| Accessibility | Read FaceTime / Slack / Notification Center buttons and press Accept, Join, Mute, Camera, Leave |
| Full Disk Access | Read `~/Library/Group Containers/group.com.apple.calendar/Calendar.sqlitedb` |
| Automation (optional fallback) | AppleScript system mic mute if the CoreAudio helper is unavailable |

CallDeck does not request Microphone or Camera capture. It only toggles mute/camera controls that already exist in the call apps or CoreAudio.

If Calendar access is denied, Join Meeting falls back to `https://meet.google.com/new` in Dia.
