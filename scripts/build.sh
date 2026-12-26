#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if ! command -v node >/dev/null 2>&1; then
  echo "Node.js 24+ is required." >&2
  exit 1
fi

NODE_MAJOR="$(node -p "process.versions.node.split('.')[0]")"
if [ "$NODE_MAJOR" -lt 24 ]; then
  echo "Node.js 24+ is required (found $(node -v))." >&2
  exit 1
fi

if ! command -v pnpm >/dev/null 2>&1; then
  echo "pnpm is required. Run: corepack enable pnpm" >&2
  exit 1
fi

pnpm install --frozen-lockfile
pnpm run build

if [ "$(uname -s)" = "Darwin" ]; then
  bash "$ROOT/scripts/build-macos.sh"
else
  echo "Skipping macOS app build on $(uname -s). TypeScript packages are built."
fi
