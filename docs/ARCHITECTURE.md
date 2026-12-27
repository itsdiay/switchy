# Switchy architecture

Switchy is a local-only call control stack. Nothing leaves the Mac.

```
Dia call extension ─┐
Stream Deck plugin ─┼─ WebSocket ─ 127.0.0.1:17890 ─ Switchy core daemon
Menu bar app ───────┘                      │
                                           ├─ Calendar.sqlitedb reader
                                           ├─ SwitchyWatcher (AX)
                                           └─ SwitchyAudio (CoreAudio)
```

## Packages

- `protocol/` shared message types, validation, and Stream Deck key mapping
- `core/` localhost bridge, priority resolver, calendar join, default-call launch, system mic fallback
- `extension/` Manifest V3 observer for Google Meet, Zoom Web, and Teams Web
- `streamdeck-plugin/` three Stream Deck+ keys
- `macos-app/` SwiftUI menu bar companion, setup wizard, calendar reader, plus native helpers
- `assets/icons/` placeholder SVG/PNG art, ready to replace

## Call sources

Browser adapters:

- Google Meet: `meet.google.com`
- Zoom Web: `*.zoom.us/wc/*` and `app.zoom.us/wc/*`
- Teams Web: `teams.microsoft.com/*` and `teams.live.com/*`

Desktop Accessibility profiles:

- FaceTime, including iPhone Continuity calls via CallServices / Notification Center
- Slack huddles
- Zoom, Discord, Telegram, WhatsApp, Microsoft Teams

Each app has its own enable/disable toggle in Settings.

## Priority

1. Incoming native call → Smart Call = Answer
2. Active native call → call mic/camera, Smart Call = Leave
3. Active Meet, Zoom Web, or Teams Web call → call mic/camera, Smart Call = Leave
4. Meet, Zoom Web, or Teams Web lobby → live mic/camera, Smart Call = Join. Status stays idle so the call-start banner and auto-mute wait until the user actually joins
5. Idle → mic and camera keys choose whether the next call starts muted or with its camera off (Switchy never unmutes or turns a camera on), Smart Call = Join Meeting or Start

If the browser extension disconnects, web call state is cleared and the daemon falls back to native calls or the system mic.

When Smart Call is idle and Calendar has no joinable meeting, the daemon launches `settings.defaultCallApp` (Google Meet by default).

## Call start banner

The Mac app shows a banner once per call, from the snapshots it already receives. `CallStart.swift` decides what counts as a new call: not one that was on when the app opened, not one that comes back after the daemon or extension reconnects, and not a key test. It waits 1.5 seconds, so a starting mute or camera-off has been applied before the state is shown. `settings.callStartBanner` turns it off.

## Security

- Bind address is `127.0.0.1` only
- WebSocket clients must present the local token from `~/Library/Application Support/Switchy/bridge.token`
- Browser origins other than `chrome-extension://` are rejected
- No analytics, no remote APIs, no microphone or camera capture
