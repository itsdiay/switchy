# CallDeck architecture

CallDeck is a local-only call control stack. Nothing leaves the Mac.

```
Dia Meet extension ─┐
Stream Deck plugin ─┼─ WebSocket ─ 127.0.0.1:17890 ─ CallDeck core daemon
Menu bar app ───────┘                      │
                                           ├─ Calendar.sqlitedb reader
                                           ├─ CallDeckWatcher (AX)
                                           └─ CallDeckAudio (CoreAudio)
```

## Packages

- `protocol/` shared message types, validation, and Stream Deck key mapping
- `core/` localhost bridge, priority resolver, calendar join, system mic fallback
- `extension/` Manifest V3 Google Meet observer and command runner
- `streamdeck-plugin/` three Stream Deck+ keys
- `macos-app/` SwiftUI menu bar companion plus native helpers
- `assets/icons/` placeholder SVG/PNG art, ready to replace

## Priority

1. Incoming FaceTime or Slack huddle → Smart Call = Answer
2. Active FaceTime, Slack huddle, or Google Meet → call mic/camera, Smart Call = Leave
3. Idle → system mic fallback, camera idle, Smart Call = Join Meeting

If the Meet extension disconnects, Meet state is cleared and the daemon falls back to native calls or the system mic.

## Security

- Bind address is `127.0.0.1` only
- WebSocket clients must present the local token from `~/Library/Application Support/CallDeck/bridge.token`
- Browser origins other than `chrome-extension://` are rejected
- No analytics, no remote APIs, no microphone or camera capture
