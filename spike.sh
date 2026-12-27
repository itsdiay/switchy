#!/bin/bash
O=$PWD/e2e; mkdir -p $O; S="$HOME/Library/Application Support/Switchy"; W="$S/runtime/SwitchyWatcher"
cat > /tmp/ax.swift <<'A'
import ApplicationServices
import AppKit
let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.switchy.menubar")[0]
func get(_ e: AXUIElement, _ k: String) -> CFTypeRef? { var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, k as CFString, &v); return v }
func walk(_ e: AXUIElement, _ d: Int) {
  let s = [kAXRoleAttribute, "AXIdentifier", kAXDescriptionAttribute, kAXTitleAttribute, kAXValueAttribute].map { get(e, $0).map { "\($0)" } ?? "" }
  print(String(repeating: " ", count: d) + s.joined(separator: " | "))
  if d < 14 { for c in (get(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { walk(c, d + 1) } }
}
func press(_ e: AXUIElement, _ id: String, _ d: Int) -> Bool {
  if get(e, "AXIdentifier") as? String == id { print(id, AXUIElementPerformAction(e, kAXPressAction as CFString).rawValue); return true }
  return d < 14 && ((get(e, kAXChildrenAttribute) as? [AXUIElement]) ?? []).contains { press($0, id, d + 1) }
}
if CommandLine.arguments.count > 1 {
  let id = CommandLine.arguments[1]
  if !((get(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute) as? [AXUIElement]) ?? []).contains(where: { press($0, id, 0) }) { print(id, "not found") }
  exit(0)
}
for w in (get(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute) as? [AXUIElement]) ?? [] { walk(w, 0) }
A
swiftc -o /tmp/ax /tmp/ax.swift
DB="/Library/Application Support/com.apple.TCC/TCC.db"
row() { sudo sqlite3 "$DB" "select client,auth_value,auth_reason from access where service='kTCCServiceAccessibility' and client like '%Switchy%'"; }
state() { echo "[$(date +%T)] $1 | alert: $(pgrep -x universalAccessAuthWarn | wc -l | xargs) | rows: $(row | tr '\n' ' ') | jobs: $(launchctl list | grep switchy | awk '{print $3}' | tr '\n' ' ') | runs: $(launchctl print gui/$(id -u)/com.switchy.axprompt 2>/dev/null | grep -m1 'runs =' | xargs) | health: $(curl -s http://127.0.0.1:17890/v1/snapshot | python3 -c 'import json,sys; print(json.load(sys.stdin)["health"]["accessibility"])')"; }
shot() { screencapture -x $O/$1.png; sips -Z 1400 $O/$1.png >/dev/null; }
press() { /tmp/ax "$1"; }
closealert() { killall universalAccessAuthWarn 2>/dev/null; }
bash scripts/install-macos.sh > $O/install.log 2>&1 || tail -30 $O/install.log
sleep 8; state "installed, nothing clicked"; shot 1-installed
open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"; sleep 6; shot 2-settings-before-click
osascript -e 'tell application "System Events" to tell process "System Settings" to get name of every window'
killall "System Settings"; sleep 1
press setup-primary; sleep 2; state "on the Accessibility step"
press setup-primary
for i in 1 2 3 4 5 6 7 8; do sleep 5; state "after Allow +$((i*5))s"; [ $i = 2 ] && shot 3-after-allow; [ $i = 3 ] && closealert && echo "closed the alert"; done
shot 4-later
echo "--- quit Switchy and open it again"; killall SwitchyMenuBar; closealert; sleep 1; open "$HOME/Applications/Switchy.app"
for i in 1 2 3; do sleep 6; state "reopened, nothing clicked"; done; shot 5-reopened
echo "--- does a silent check list the helper?"
launchctl remove com.switchy.axprompt; closealert
launchctl unload "$HOME/Library/LaunchAgents/com.switchy.core.plist"; killall SwitchyWatcher
sudo sqlite3 "$DB" "delete from access where client like '%SwitchyWatcher%'"; sudo killall tccd; sleep 2; state "row deleted"
launchctl load "$HOME/Library/LaunchAgents/com.switchy.core.plist"; sleep 8; state "service only checks silently"
killall "System Settings"; open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"; sleep 6; shot 6-silent-list
echo "--- allow while alert is up"
launchctl submit -l com.switchy.axprompt -- "$W" --prompt-accessibility; sleep 4; state "prompted"
sudo sqlite3 "$DB" "update access set auth_value=2 where client like '%SwitchyWatcher%'"; sudo killall tccd
for i in 1 2 3; do sleep 6; state "allowed"; done; shot 7-allowed
