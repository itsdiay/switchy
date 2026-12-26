# CallDeck

Local macOS call control for Stream Deck+. CallDeck watches Google Meet in Dia, Slack huddles, FaceTime, and the system mic, then drives three Stream Deck keys: mute, smart call, and camera.

This is a code-only local tool. The daemon binds to `127.0.0.1`, makes no external network requests, and does not capture microphone or camera audio.

## What v1 includes

- Local core daemon and WebSocket bridge on `127.0.0.1:17890`
- SwiftUI menu bar companion with a 340px dark popover
- Unpacked Manifest V3 extension for Google Meet in Dia
- Stream Deck+ plugin with Mute Mic, Smart Call, and Camera
- Calendar join from the macOS Calendar database, with a Meet fallback
- Placeholder 144×144 SVG/PNG icons that can be swapped when final art is ready

## Requirements

- macOS 14+ on Apple Silicon
- Node.js 24+
- Stream Deck 7.1+
- Dia with unpacked extension support
- Accessibility permission for FaceTime and Slack
- Full Disk Access for Calendar join

## Build and test

```bash
nvm use 24
npm install
npm test
npm run build
```

`npm test` covers the state aggregator, calendar link extraction, calendar selection, and the extension/bridge message protocol.

## Install on a Mac

```bash
bash scripts/install-macos.sh
```

Then:

1. Grant Accessibility to `CallDeckWatcher` and `CallDeck.app`
2. Grant Full Disk Access so the daemon can read Calendar
3. In Dia, load unpacked `extension/`
4. Restart Stream Deck if needed and add the three CallDeck keys

Manual pieces:

```bash
# daemon only
npm start

# Stream Deck plugin folder
~/Library/Application Support/com.elgato.StreamDeck/Plugins/com.calldeck.controls.sdPlugin
```

## Repo layout

```
protocol/              shared types and message validation
core/                  localhost daemon, aggregator, calendar, mic fallback
extension/             Dia / Chrome MV3 Meet bridge
streamdeck-plugin/     Elgato plugin
macos-app/             menu bar app, AX watcher, CoreAudio helper
assets/icons/          placeholder SVG/PNG art
scripts/               build, icon generation, macOS install
```

## Call behavior

- Incoming FaceTime or Slack huddle wins the Smart Call key and shows Answer
- An active call overrides the system mic fallback
- If the Meet extension disconnects, CallDeck drops Meet state and falls back cleanly
- Join Meeting reads Calendar for events active now or starting within the lookahead window, skips all-day / holiday / cancelled / declined events, and opens Meet, Zoom, Slack, Teams, Webex, Whereby, Jitsi, or FaceTime links
- If nothing joinable is scheduled, Join opens `https://meet.google.com/new` in Dia

## Design swap

Placeholder icons live in `assets/icons/`. See `docs/DESIGN-HANDOFF.md` for the filenames to replace. The menu bar layout is intentionally simple so final visual styling can land without changing the daemon protocol.

## Privacy

See `docs/ARCHITECTURE.md` and `docs/PERMISSIONS.md`. CallDeck talks only to local processes and local Apple APIs.
