#!/bin/bash
# runs on the mac runner
O=$PWD/e2e/$(sw_vers -productVersion | cut -d. -f1); mkdir -p $O
S="$HOME/Library/Application Support/Switchy"; mkdir -p "$S"
echo '{"previewKeyStates":true,"previewScene":"meet-muted"}' > "$S/settings.json"
bash scripts/install-macos.sh > $O/install.log 2>&1 || tail -30 $O/install.log
cat > /tmp/wall.swift <<'A'
import AppKit
func make(_ p: String, _ cs: [NSColor]) { let i = NSImage(size: NSSize(width: 1024, height: 768)); i.lockFocus()
 NSGradient(colors: cs)!.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 768), angle: 35)
 for k in 0..<12 { NSColor.white.setFill(); NSRect(x: 420 + (k % 3) * 150, y: 80 + k * 55, width: 90, height: 14).fill() }
 i.unlockFocus(); try! NSBitmapImageRep(data: i.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: p)) }
make("/tmp/color.png", [.systemOrange, .systemPink, .systemBlue, .systemTeal]); make("/tmp/white.png", [.white, .white])
try! NSWorkspace.shared.setDesktopImageURL(URL(fileURLWithPath: CommandLine.arguments[1]), for: NSScreen.main!, options: [:])
A
swiftc -o /tmp/wall /tmp/wall.swift; /tmp/wall /tmp/color.png
sleep 5
screencapture -x $O/0-window.png
osascript -e 'tell application "System Events" to tell process "SwitchyMenuBar" to get {position, size} of window 1' > $O/window.txt 2>&1
osascript -e 'tell application "System Events" to tell process "SwitchyMenuBar" to click (first button of window 1 whose description is "Settings")' >> $O/window.txt 2>&1
sleep 2; screencapture -x $O/0-window-settings.png
osascript -e 'tell application "System Events" to tell process "SwitchyMenuBar" to get {position, size} of window 1' >> $O/window.txt 2>&1
osascript -e 'tell application "System Events" to tell process "SwitchyMenuBar" to click (first button of window 1 whose subrole is "AXCloseButton")' 2>&1 | head -2
true || osascript -e 'tell application "System Events" to tell process "SwitchyMenuBar" to click button 1 of window 1' 2>&1 | head -2
sleep 1; screencapture -x $O/1-bar.png
osascript -e 'tell application "System Events" to tell process "SwitchyMenuBar" to click menu bar item 1 of menu bar 2' 2>&1 | head -2
sleep 2; screencapture -x $O/2-open.png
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
for w in (get(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute) as? [AXUIElement]) ?? [] { walk(w, 0) }
A
swiftc -o /tmp/ax /tmp/ax.swift
cat > /tmp/click.swift <<'A'
import CoreGraphics
import Foundation
let p = CGPoint(x: Double(CommandLine.arguments[1])!, y: Double(CommandLine.arguments[2])!)
for t in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] { CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap); usleep(80000) }
A
swiftc -o /tmp/click /tmp/click.swift
/tmp/ax > $O/ax-main.txt 2>&1
/tmp/click 772 60; sleep 2; screencapture -x $O/3-settings.png; /tmp/ax > $O/ax-settings.txt 2>&1
/tmp/click 656 602; sleep 1; cat "$S/settings.json" > $O/s-testing.json; screencapture -x $O/4-incoming.png
/tmp/click 706 437; sleep 1; screencapture -x $O/5-menu.png
osascript -e 'tell application "System Events" to key code 53'; sleep 1
/tmp/click 100 400; sleep 2; screencapture -x $O/6-closed.png; cat "$S/settings.json" > $O/s-closed.json
/tmp/wall /tmp/white.png; sleep 8; osascript -e 'tell application "System Events" to tell process "SwitchyMenuBar" to click menu bar item 1 of menu bar 2' >/dev/null; sleep 2; screencapture -x $O/7-white.png
tail -5 "$S/core.err.log" > $O/core.err.txt
for f in $O/*.png; do sips -Z 1600 $f >/dev/null; done; sw_vers > $O/os.txt; rm -f $O/install.log
