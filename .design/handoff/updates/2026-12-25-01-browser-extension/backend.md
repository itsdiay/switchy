# Shared backend work, Sync 25 Dec #1
What the designs need from `protocol/`, `core/` and the helpers. Described here, not built. Checked against `main` at `9b3d606`.

## B1 A "start" state for Smart Call
Today the key says Join whenever nothing is on, and `joinMeeting()` quietly opens the default app if it finds no meeting. The design shows which of the two will happen.
- Add `"start"` to `SmartCallKeyState`.
- Idle with `nextMeeting` set: `join`. Idle without it, including when Calendar is off or not permitted: `start`.
- `start` launches `settings.defaultCallApp`, as the fallback does now.
- Touches `types.ts`, `keys.ts`, `aggregator.ts`, `bridge.ts`, `render.ts` and `PopoverView.swift`.

## B2 iPhone calls
The watcher already labels these "iPhone Call", but the snapshot replaces it with "FaceTime" and reports a camera.
- Pass the difference through the snapshot for incoming and active calls, for example `via: "iphone"`.
- Report `cameraAvailable: false` for them.

## B3 Where the call is, and its title
- Say whether the active call is web or desktop, so the extension row can read "Meet tab", "Zoom tab" or "Teams tab" only for web calls.
- Add the call's title (`MeetCallState.title` exists but is not in the snapshot), and the caller's name when Accessibility exposes one. With no name, show the app name.

## B4 Popup to background messages
The popup only calls `/health` today. Give `background.ts` messages for:
- reading connection state, port, the current call and whether its tab is in front
- toggling mic and camera on that tab
- bringing the tab to front
- reconnecting now

Running time can come from `startedAt` in the snapshots the extension already receives.

## B5 Test scenes
The Settings test strip has four tabs: Start, Join, Incoming, In call. Add a scene for `start`, and incoming scenes for the apps that have none (Discord, Telegram, WhatsApp, Teams, iPhone). Preview scenes block real commands, so preview must be turned off when Settings or the popover closes.

## B6 Icon script
`scripts/generate-icons.mjs` **writes** the placeholder SVGs, and `npm run build` runs it. Final art dropped into `assets/icons/svg/` would be overwritten. Change it to copy the source files before adding the new art.
