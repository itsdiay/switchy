#!/bin/bash
. ./lib.sh app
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
state() { echo "[$(date +%T)] $1 | windows: $(/tmp/wins) | row: $(rows SwitchyWatcher) | job: $(launchctl list | grep -c axprompt) | health: $(health)"; }
press() { /tmp/ax "$1"; }
launchctl submit -l com.switchy.axprompt -- /usr/bin/true; echo "old job present: $(launchctl list | grep -c axprompt)"
bash scripts/install-macos.sh > $O/install.log 2>&1 || tail -30 $O/install.log
for i in 1 2 3; do sleep 3; state "installed, nothing clicked"; done; shot 1-installed
press setup-primary; sleep 2; state "on the Accessibility step"; press setup-primary
for i in 1 2 3; do sleep 4; state "clicked Allow"; done; shot 2-allow
killall universalAccessAuthWarn && echo "closed the alert"; for i in 1 2 3; do sleep 4; state "later"; done; shot 3-later
sudo sqlite3 "$DB" "update access set auth_value=2 where client like '%SwitchyWatcher%'"; sudo killall tccd
for i in 1 2 3 4; do sleep 4; state "switched on"; done; shot 4-on
sleep 5; press setup-primary; /tmp/ax > $O/ax-end.txt
