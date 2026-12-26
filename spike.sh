#!/bin/bash
sudo defaults write /Users/runner/Library/Preferences/com.apple.universalaccess reduceTransparency -bool false; sudo chown runner /Users/runner/Library/Preferences/com.apple.universalaccess.plist; killall cfprefsd; sleep 1
O=$PWD/e2e/w$(sw_vers -productVersion | cut -d. -f1); mkdir -p $O; export O
S="$HOME/Library/Application Support/Switchy"; mkdir -p "$S"
echo '{"previewKeyStates":false,"browserApp":"TextEdit","preferredStartMuted":true,"preferredStartCameraOff":false}' > "$S/settings.json"
cat > /tmp/wall.swift <<'A'
import AppKit
let i = NSImage(size: NSSize(width: 1024, height: 768)); i.lockFocus()
NSGradient(colors: [.systemOrange, .systemPink, .systemBlue, .systemTeal])!.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 768), angle: 35)
i.unlockFocus(); try! NSBitmapImageRep(data: i.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "/tmp/color.png"))
try! NSWorkspace.shared.setDesktopImageURL(URL(fileURLWithPath: "/tmp/color.png"), for: NSScreen.main!, options: [:])
A
cat > /tmp/ax.swift <<'A'
import AppKit
import ApplicationServices
let a = CommandLine.arguments
if a[1] == "mouse" {
  let p = CGPoint(x: Double(a[2])!, y: Double(a[3])!)
  var types: [CGEventType] = [.mouseMoved]
  if a.count > 4 { types += [.leftMouseDown, .leftMouseUp] }
  for t in types { CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap); usleep(80000) }
  exit(0)
}
func get(_ e: AXUIElement, _ k: String) -> CFTypeRef? { var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, k as CFString, &v); return v }
func frame(_ e: AXUIElement) -> [Double] {
  var p = CGPoint.zero, s = CGSize.zero
  if let v = get(e, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
  if let v = get(e, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &s) }
  return [p.x, p.y, s.width, s.height]
}
var found: [String: Any] = [:]
func walk(_ e: AXUIElement, _ d: Int) {
  if let id = get(e, "AXIdentifier") as? String, !id.isEmpty {
    if a[1] == "press", id == a[2] { print(AXUIElementPerformAction(e, kAXPressAction as CFString).rawValue); exit(0) }
    found[id] = ["value": "\(get(e, kAXValueAttribute) ?? "" as CFString)", "frame": frame(e)]
  }
  if d < 14 { for c in (get(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { walk(c, d + 1) } }
}
let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.switchy.menubar")[0]
for w in (get(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute) as? [AXUIElement]) ?? [] { walk(w, 0) }
let windows = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]])
  .filter { $0[kCGWindowOwnerPID as String] as? Int32 == app.processIdentifier }
  .map { ["layer": $0[kCGWindowLayer as String]!, "bounds": $0[kCGWindowBounds as String]!, "alpha": $0[kCGWindowAlpha as String]!] }
print(String(data: try! JSONSerialization.data(withJSONObject: ["ids": found, "windows": windows, "front": NSWorkspace.shared.frontmostApplication?.localizedName ?? ""]), encoding: .utf8)!)
A
(cd /tmp && swiftc -o wall wall.swift && ./wall) & swiftc -o /tmp/ax /tmp/ax.swift &
bash scripts/install-macos.sh > $O/install.log 2>&1 || tail -30 $O/install.log
wait %1 %2
defaults write com.switchy.menubar setupFinishedWith -array; killall SwitchyMenuBar; sleep 2
echo "Notes for the call" > /tmp/notes.txt; open -a TextEdit /tmp/notes.txt; open -g "$HOME/Applications/Switchy.app"; sleep 9
cp spike.mjs core/spike.mjs; (cd core && node spike.mjs 2>&1 | tee $O/result.txt)
tail -5 "$S/core.err.log"; for f in $O/*.png; do sips -Z 1600 $f >/dev/null; done; sw_vers | tee $O/os.txt
