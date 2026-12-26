import AppKit
import SwiftUI
import XCTest
@testable import SwitchyMenuBar
@MainActor final class MainWin: XCTestCase {
  func testMain() throws {
    let m = AppModel(); m.client.snapshot = BoardFixtures.snapshot("free"); m.client.connected = true; m.refreshSetup()
    let h = NSHostingView(rootView: MainWindowView(model: m)); let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
    w.isReleasedWhenClosed = false; w.contentView = h; w.orderFront(nil); RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    let r = h.bitmapImageRepForCachingDisplay(in: h.bounds)!; h.cacheDisplay(in: h.bounds, to: r)
    try r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["SWITCHY_SHOTS_DIR"]! + "/Main.png"))
  }
}
