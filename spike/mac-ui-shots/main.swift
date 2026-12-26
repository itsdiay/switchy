// Proof of concept: draws the real PopoverView with fixture data, no daemon needed.
import AppKit
import SwiftUI

func fixture(status: String, app: String, mic: String, camera: String, call: String, ready: Bool) -> Snapshot {
    Snapshot(
        status: status, source: app.isEmpty ? "none" : "meet", appLabel: app,
        durationMs: status == "in-call" ? 1_453_000 : nil, startedAt: nil, incoming: nil,
        micMuted: false, cameraOff: false, cameraAvailable: camera != "idle",
        micMode: "call", smartCall: call,
        keys: KeyStates(mic: mic, camera: camera, smartCall: call),
        health: HealthState(daemon: true, plugin: ready, extensionConnected: ready,
                            accessibility: ready, calendar: ready, watcher: ready),
        settings: SettingsState(sources: .allEnabled, calendarLookaheadMinutes: 15, browserApp: "Dia",
                                defaultCallApp: "meet", previewKeyStates: false, previewScene: "idle"),
        nextMeeting: nil, preview: false, updatedAt: 0)
}

@MainActor func shoot(_ name: String, _ snapshot: Snapshot, to dir: String) {
    let model = AppModel()
    model.client.snapshot = snapshot
    model.client.connected = true
    model.refreshSetup()
    let host = NSHostingView(rootView: PopoverView(model: model).frame(width: 340, height: 560))
    host.frame = NSRect(x: 0, y: 0, width: 340, height: 560)
    let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: .darkAqua)
    window.contentView = host
    window.makeKeyAndOrderFront(nil)
    RunLoop.main.run(until: Date().addingTimeInterval(1))
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 680, pixelsHigh: 1120, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = host.bounds.size
    host.cacheDisplay(in: host.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    p.arguments = ["-x", "-o", "-l", "\(window.windowNumber)", "\(dir)/\(name)-screen.png"]
    try? p.run(); p.waitUntilExit()
    window.orderOut(nil)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let dir = CommandLine.arguments[1]
MainActor.assumeIsolated {
    shoot("nothing-on", fixture(status: "idle", app: "", mic: "unmuted", camera: "idle", call: "start", ready: true), to: dir)
    shoot("in-call", fixture(status: "in-call", app: "Google Meet", mic: "unmuted", camera: "on", call: "leave", ready: true), to: dir)
    shoot("needs-setup", fixture(status: "idle", app: "", mic: "unmuted", camera: "idle", call: "start", ready: false), to: dir)
}
