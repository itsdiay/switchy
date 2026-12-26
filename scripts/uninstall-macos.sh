#!/usr/bin/env bash
set -euo pipefail

if [ "$(uname -s)" != "Darwin" ]; then
  echo "uninstall-macos.sh must be run on macOS." >&2
  exit 1
fi

LAUNCH_AGENT="$HOME/Library/LaunchAgents/com.calldeck.core.plist"
launchctl unload "$LAUNCH_AGENT" >/dev/null 2>&1 || true
rm -f "$LAUNCH_AGENT"
rm -rf "$HOME/Applications/CallDeck.app"
rm -rf "$HOME/Library/Application Support/com.elgato.StreamDeck/Plugins/com.calldeck.controls.sdPlugin"
echo "Removed CallDeck launch agent, menu bar app, and Stream Deck plugin."
echo "Left $HOME/Library/Application Support/CallDeck in place (token and settings)."
