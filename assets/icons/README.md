# Placeholder icons

These SVGs are the source of truth for v1. PNG copies are generated for Stream Deck and the Dia extension. The Switchy app mark lives in `macos-app/Resources/switchy-icon.svg` and is also used for `app-icon` and `plugin-icon`.

The mark is a speech bubble that is also a switch, on near-black `#0C0E11`. The knob shows the state: blue when connected, green in a call, amber and slid left when disconnected. There are three drawings of it. When the mark changes, change every copy:

- **Large (48 px and up):** `switchy-icon.svg`, `app-icon.svg`, `plugin-icon.svg`, `extension/icons/*-128.svg`, and `largeMarkOn` / `largeMarkOff` in `Art.swift`.
- **Small (32 px and under, and inside the app):** `extension/icons/*-small.svg`, `markOn` / `markOff` in `Art.swift`, and `mark` in `extension/src/popup.ts`.
- **One color:** `menu-bar-template.svg` and `category-icon.svg`.

Replace files in `svg/` with final Claude Design art, keep the same filenames, then run `pnpm run icons`.
