#!/usr/bin/env bash
set -euo pipefail

if [ "$(uname -s)" != "Darwin" ]; then
  echo "uninstall-macos.sh must be run on macOS." >&2
  exit 1
fi

LAUNCH_AGENT="$HOME/Library/LaunchAgents/com.switchy.core.plist"
launchctl unload "$LAUNCH_AGENT" >/dev/null 2>&1 || true
rm -f "$LAUNCH_AGENT"
launchctl remove com.switchy.axprompt >/dev/null 2>&1 || true
launchctl remove com.switchy.axcheck >/dev/null 2>&1 || true
rm -rf "$HOME/Applications/Switchy.app"
rm -rf "$HOME/Library/Application Support/com.elgato.StreamDeck/Plugins/com.switchy.controls.sdPlugin"
echo "Removed Switchy launch agent, menu bar app, and Stream Deck plugin."
echo "Left $HOME/Library/Application Support/Switchy in place (token and settings)."
