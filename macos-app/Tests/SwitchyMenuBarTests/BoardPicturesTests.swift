import AppKit
import SwiftUI
import XCTest
@testable import SwitchyMenuBar

/// Draws the real popover in every state on the design boards. Fails if one is not the designed size.
/// With SWITCHY_SHOTS_DIR set, also saves a sheet per board with the design beside the app.
@MainActor
final class BoardPicturesTests: XCTestCase {
    private struct Shot: Decodable {
        struct State: Decodable {
            var label: String
            var props: [String: String]
        }

        var preview: String
        var states: [State]
    }

    private struct Picture {
        var label: String
        var design: NSRect
        var app: NSBitmapImageRep?
    }

    private let handoff = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent(".design/handoff/updates/2026-12-25-02-menu-bar-app")

    func testEveryBoardState() throws {
        CallAppIcon.usesInstalledIcons = false
        defer { CallAppIcon.usesInstalledIcons = true }
        let shots = try JSONDecoder().decode([Shot].self, from: Data(contentsOf: handoff.appendingPathComponent("shots.json")))
        var drawn = 0
        for shot in shots where !shot.states.isEmpty {
            var pictures: [Picture] = []
            for (index, state) in shot.states.enumerated() {
                let settings = state.props["view"] == "settings"
                let size = NSSize(width: 340, height: settings ? 710 : 389)
                // The boards are from before the call start banner's switch.
                let bannerSwitch: CGFloat = settings ? 32 : 0
                // Boards place four popovers in a row, 477 points apart.
                let origin = NSPoint(x: 64 + 477 * (index % 4), y: 89 + 474 * (index / 4))
                var picture = Picture(label: state.label, design: NSRect(origin: origin, size: size))
                // An open menu is a separate system window, so it cannot be drawn here.
                if state.props["menu"] != "open" {
                    let app = draw(state.props["scenario"] ?? "free", settings: settings)
                    XCTAssertEqual(app.size.width, size.width, accuracy: 1, state.label)
                    XCTAssertEqual(app.size.height, size.height + bannerSwitch, accuracy: 3, state.label)
                    picture.app = app
                    drawn += 1
                }
                pictures.append(picture)
            }
            if let folder = ProcessInfo.processInfo.environment["SWITCHY_SHOTS_DIR"] {
                try save(pictures, preview: shot.preview, in: URL(fileURLWithPath: folder))
            }
        }
        XCTAssertEqual(drawn, 19)
    }

    /// The window has no board. It shows the popover's content and nothing else, so it must hug it.
    func testMainWindowHugsThePopover() throws {
        CallAppIcon.usesInstalledIcons = false
        defer { CallAppIcon.usesInstalledIcons = true }
        let model = AppModel()
        model.clock = { BoardFixtures.now }
        model.client.snapshot = BoardFixtures.snapshot("free")
        model.client.connected = true
        let app = draw(MainWindowView(model: model).background(Color(hex: 0x24425F)))
        XCTAssertEqual(app.size.width, 340, accuracy: 1)
        XCTAssertEqual(app.size.height, 389 + MainWindowView.titleBarHeight, accuracy: 3)
        try save(app, as: "MainWindow")
    }

    /// The wizard's design is on the canvas only, so these pictures have no design beside them.
    func testEverySetupState() throws {
        CallAppIcon.usesInstalledIcons = false
        defer { CallAppIcon.usesInstalledIcons = true }
        let all = Set(SetupItem.allCases)
        func item(_ item: SetupItem, _ phase: SetupFlow.Phase) -> SetupFlow {
            var working = Set(SetupItem.allCases.prefix { $0 != item })
            if phase == .ok { working.insert(item) }
            var flow = SetupFlow(at: .item(item), facts: .init(working: working))
            flow.phase = phase
            return flow
        }
        let states: [(String, SetupFlow)] = [
            ("Welcome", SetupFlow(facts: .init(working: [.deck]))),
            ("Accessibility", item(.access, .ask)),
            ("Calendar", item(.calendar, .ask)),
            ("Browser extension", item(.browser, .ask)),
            ("Stream Deck", item(.deck, .ask)),
            ("Finished", SetupFlow(at: .done, facts: .init(working: all))),
            ("Accessibility, waiting", item(.access, .waiting)),
            ("Accessibility, on but not working", item(.access, .stuck)),
            ("Accessibility, turned on", item(.access, .ok)),
            ("Calendar, not allowed", item(.calendar, .denied)),
            ("Browser, adding the extension", item(.browser, .waiting)),
            ("Stream Deck app missing", item(.deck, .missing)),
            ("Finished with steps skipped", SetupFlow(at: .done, facts: .init(working: [.access, .browser]))),
            ("Background service stopped", SetupFlow(at: .down)),
            ("Opened later, one permission lost", SetupFlow(at: .review, facts: .init(working: all.subtracting([.access])))),
            ("Calendar, waiting", item(.calendar, .waiting)),
            ("Calendar, allowed", item(.calendar, .ok)),
            ("Browser, connected", item(.browser, .ok)),
            ("Stream Deck, waiting", item(.deck, .waiting)),
            ("Stream Deck, connected", item(.deck, .ok)),
            ("Opened later, all working", SetupFlow(at: .review, facts: .init(working: all))),
        ]
        let model = AppModel()
        let cell = NSSize(width: 560, height: 628)
        let rows = CGFloat((states.count + 2) / 3)
        let sheet = Self.bitmap(NSSize(width: cell.width * 3 + 40, height: cell.height * rows + 20))
        for (index, state) in states.enumerated() {
            let wizard = SetupWizard(model: model, flow: state.1)
            let app = draw(SetupView(wizard: wizard).background(Color(hex: 0x24425F)))
            XCTAssertEqual(app.size, SetupView.size, state.0)
            let left = 40 + cell.width * CGFloat(index % 3), top = sheet.size.height - 20 - cell.height * CGFloat(index / 3)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: sheet)
            write(state.0, at: NSPoint(x: left, y: top - 20))
            app.draw(in: NSRect(x: left, y: top - 28 - app.size.height, width: app.size.width, height: app.size.height))
            NSGraphicsContext.restoreGraphicsState()
        }
        try save(sheet, as: "Setup")
    }

    private func save(_ picture: NSBitmapImageRep, as name: String) throws {
        guard let folder = ProcessInfo.processInfo.environment["SWITCHY_SHOTS_DIR"] else { return }
        let url = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try XCTUnwrap(picture.representation(using: .png, properties: [:])).write(to: url.appendingPathComponent("\(name).png"))
    }

    private func draw(_ scenario: String, settings: Bool) -> NSBitmapImageRep {
        let model = AppModel()
        model.clock = { BoardFixtures.now }
        model.screenHeight = { 900 }
        model.client.snapshot = BoardFixtures.snapshot(scenario)
        model.client.connected = model.client.snapshot != nil
        // Stand-in for the desktop behind the translucent popover.
        return draw(PopoverView(model: model, showsSettings: settings).background(Color(hex: 0x24425F)))
    }

    private func draw(_ view: some View) -> NSBitmapImageRep {
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFront(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        window.setContentSize(host.fittingSize)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        let bitmap = Self.bitmap(host.bounds.size)
        host.cacheDisplay(in: host.bounds, to: bitmap)
        window.close()
        return bitmap
    }

    private static func bitmap(_ size: NSSize) -> NSBitmapImageRep {
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        bitmap.size = size
        return bitmap
    }

    private func save(_ pictures: [Picture], preview: String, in folder: URL) throws {
        let design = try XCTUnwrap(NSImage(contentsOf: handoff.appendingPathComponent(preview)))
        let cell = NSSize(width: 720, height: pictures[0].design.height + 64)
        let rows = (pictures.count + 1) / 2
        let sheet = Self.bitmap(NSSize(width: cell.width * 2 + 20, height: cell.height * CGFloat(rows) + 20))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: sheet)
        NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 1).setFill()
        NSRect(origin: .zero, size: sheet.size).fill()
        for (index, picture) in pictures.enumerated() {
            let left = 20 + cell.width * CGFloat(index % 2)
            let top = sheet.size.height - 20 - cell.height * CGFloat(index / 2)
            write("\(picture.label): design, then app", at: NSPoint(x: left, y: top - 20))
            let box = NSRect(x: left, y: top - 30 - picture.design.height, width: 340, height: picture.design.height)
            let source = NSRect(
                x: picture.design.minX, y: design.size.height - picture.design.maxY, width: 340, height: picture.design.height
            )
            design.draw(in: box, from: source, operation: .copy, fraction: 1)
            if let app = picture.app {
                app.draw(in: NSRect(x: left + 350, y: top - 30 - app.size.height, width: app.size.width, height: app.size.height))
            } else {
                write("Not drawn: this is a system menu", at: NSPoint(x: left + 360, y: box.midY))
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = URL(fileURLWithPath: preview).deletingPathExtension().lastPathComponent
        try XCTUnwrap(sheet.representation(using: .png, properties: [:]))
            .write(to: folder.appendingPathComponent("\(name).png"))
    }

    private func write(_ text: String, at point: NSPoint) {
        (text as NSString).draw(at: point, withAttributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor.white,
        ])
    }
}
