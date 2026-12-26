---
trigger: always_on
alwaysApply: true
---

# Local development

Use pnpm, pinned by `packageManager` in `package.json`, with Node.js 24+. Enable it with `corepack enable pnpm`. Commit `pnpm-lock.yaml` when dependencies change.

- Install: `pnpm install --frozen-lockfile`
- Check: `pnpm run verify` (CSS tokens, type checking, tests, and TypeScript builds)
- Build everything, including the Swift app on macOS: `bash scripts/build.sh`
- Start the daemon: `pnpm start`
- Install on a Mac: `bash scripts/install-macos.sh`

The daemon binds to `127.0.0.1:17890` by default. Optional environment variables are `SWITCHY_PORT`, `SWITCHY_WATCHER`, and `SWITCHY_AUDIO`. The daemon generates its own bridge token; never expose or commit it. Switchy runs locally and makes no external network requests.

Load the unpacked browser extension from `extension/`. The Swift menu bar app is in `macos-app/` and requires macOS 14+ and Swift 5.9+.
