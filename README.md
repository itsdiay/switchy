# Switchy

Local macOS call control for Stream Deck+. Switchy watches Google Meet, Zoom, Slack huddles, FaceTime, Discord, Telegram, WhatsApp, Microsoft Teams, and the system mic, then drives three Stream Deck keys: mute, smart call, and camera.

This is a code-only local tool. The daemon binds to `127.0.0.1`, makes no external network requests, and does not capture microphone or camera audio.

## What v1.1 includes

- Local core daemon and WebSocket bridge on `127.0.0.1:17890`
- SwiftUI menu bar companion with a 340px dark popover, app logos on calls, and its own Settings view
- Unpacked Manifest V3 extension for Google Meet, Zoom Web (`*.zoom.us/wc/*`, `app.zoom.us/wc/*`), and Teams Web (`teams.microsoft.com/*`, `teams.live.com/*`) in Dia
- macOS Accessibility control for FaceTime (including iPhone Continuity calls), Slack, Zoom, Discord, Telegram, WhatsApp, and Microsoft Teams
- Stream Deck+ plugin with Mute Mic, Smart Call, and Camera
- Calendar join from the macOS Calendar database
- Configurable **Default Call App** used when Smart Call is idle and no meeting link is found
- Switchy logo on the macOS app, menu bar, and browser extension
- Banner when a call starts, with its real mic and camera state. Turn it off in Settings
- Four-step setup for Accessibility, Calendar, the browser extension, and Stream Deck

## Requirements

- macOS 14+ on Apple Silicon
- Node.js 24+
- pnpm 10 (the version is pinned in `package.json`; run `corepack enable pnpm`)
- Stream Deck 7.1+
- Dia with unpacked extension support
- Accessibility permission for the supported desktop call apps and Notification Center
- Calendar permission to join meetings

## Build and test

```bash
nvm use 24
pnpm install --frozen-lockfile
pnpm test
pnpm run typecheck
pnpm run build
```

`pnpm test` covers the state aggregator, calendar link extraction, calendar selection, extension host/adapter matching, default-call fallback, and the extension/bridge message protocol.

## Install on a Mac

```bash
bash scripts/install-macos.sh
```

Then Switchy opens its setup. Every step can be skipped, and each ticks itself off once it works. Reopen `Switchy.app` from Spotlight or Finder anytime: it shows your call controls, or setup if a permission was turned off. To check setup yourself, open Settings in that window and press Check setup.

Manual pieces:

```bash
# daemon only
pnpm start

# Stream Deck plugin folder
~/Library/Application Support/com.elgato.StreamDeck/Plugins/com.switchy.controls.sdPlugin
```

## Call behavior

- Incoming FaceTime, Slack, Zoom, Discord, Telegram, WhatsApp, or Teams calls win the Smart Call key and show Answer
- FaceTime handling also covers iPhone Continuity calls that arrive through macOS CallServices and Notification Center banners
- An active call overrides the system mic fallback
- Native desktop calls take priority over a browser call in Meet, Zoom Web, or Teams Web
- If the browser extension disconnects, Switchy drops web call state and falls back cleanly
- Each supported app can be enabled or disabled in the menu bar Settings
- Join Meeting reads Calendar for events active now or starting within the lookahead window, skips all-day / holiday / cancelled / declined events, and opens Meet, Zoom, Slack, Teams, Webex, Whereby, Jitsi, or FaceTime links
- If nothing joinable is scheduled, Smart Call launches a new call in the configured Default Call App (Google Meet by default)

## Design swap

Placeholder icons live in `assets/icons/`. See `docs/DESIGN-HANDOFF.md` for the filenames to replace, the app badges, and the Settings controls. The menu bar layout is intentionally simple so final visual styling can land without changing the daemon protocol.

## Privacy

See `docs/ARCHITECTURE.md` and `docs/PERMISSIONS.md`. Switchy talks only to local processes and local Apple APIs.
