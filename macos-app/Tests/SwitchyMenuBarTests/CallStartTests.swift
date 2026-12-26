import AppKit
import SwiftUI
import XCTest
@testable import SwitchyMenuBar

final class CallStartTests: XCTestCase {
    private var calls = CallStart()
    private var now = BoardFixtures.now

    override func setUp() {
        calls = CallStart()
        now = BoardFixtures.now
    }

    @discardableResult
    private func see(_ scenario: String, after seconds: TimeInterval = 20, change: (inout Snapshot) -> Void = { _ in }) -> CallStart.Change? {
        now.addTimeInterval(seconds)
        var snapshot = BoardFixtures.snapshot(scenario)!
        change(&snapshot)
        return calls.update(snapshot, now: now)
    }

    func testANewCallStartsOnceAndEnds() {
        XCTAssertNil(see("free"))
        XCTAssertEqual(see("call"), .started(answered: false))
        XCTAssertNil(see("call") { $0.keys.mic = "muted" })
        XCTAssertNil(see("call") { $0.callTitle = "Renamed" })
        XCTAssertEqual(see("free"), .ended)
        XCTAssertEqual(see("call"), .started(answered: false))
    }

    func testAnsweringACall() {
        see("free")
        XCTAssertNil(see("incoming-iphone"))
        // Between the ring and the call there can be a moment with neither.
        XCTAssertNil(see("free", after: 2))
        XCTAssertEqual(see("call-iphone", after: 1), .started(answered: true))
    }

    func testACallThatWasOnWhenSwitchyOpenedIsNotNew() {
        XCTAssertNil(see("call"))
        XCTAssertNil(see("call"))
    }

    func testACallReportedJustAfterOpeningIsNotNew() {
        see("free")
        XCTAssertNil(see("call", after: 3))
    }

    func testADeclinedCallDuringACallChangesNothing() {
        see("free")
        see("call")
        XCTAssertNil(see("incoming-iphone"))
        XCTAssertNil(see("call"))
    }

    func testAnotherAppsCallIsNew() {
        see("free")
        see("call")
        XCTAssertEqual(see("call-muted"), .started(answered: false))
    }

    func testAKeyTestIsNotACall() {
        see("free")
        XCTAssertNil(see("call") { $0.preview = true })
        XCTAssertNil(see("free"))
        see("call")
        XCTAssertNil(see("free") { $0.preview = true })
        XCTAssertNil(see("call"))
    }

    func testACallThatBlinksIsNotNew() {
        see("free")
        see("call")
        XCTAssertEqual(see("free"), .ended)
        XCTAssertNil(see("call", after: 2))
    }

    func testACallIsNotNewWhenTheExtensionComesBack() {
        see("free")
        see("call")
        XCTAssertEqual(see("free") { $0.health.extensionConnected = false }, .ended)
        XCTAssertNil(see("free", after: 45))
        XCTAssertNil(see("call", after: 4))
        // But a call well after that is.
        see("free") { $0.health.extensionConnected = false }
        see("free")
        XCTAssertEqual(see("call"), .started(answered: false))
    }

    func testWhatTheBannerSays() throws {
        let meet = try XCTUnwrap(CallBannerState(BoardFixtures.snapshot("call")!, answered: false))
        XCTAssertEqual(meet.spoken, "Joining Weekly sync. Mic on, camera on.")
        let slack = try XCTUnwrap(CallBannerState(BoardFixtures.snapshot("call-muted")!, answered: false))
        XCTAssertEqual(slack.spoken, "Joining #design. Muted, camera off.")
        let iphone = try XCTUnwrap(CallBannerState(BoardFixtures.snapshot("call-iphone")!, answered: true))
        XCTAssertNil(iphone.cameraOff)
        XCTAssertEqual(iphone.spoken, "Answering Maya Chen. Mic on.")
        XCTAssertNil(CallBannerState(BoardFixtures.snapshot("free")!, answered: false))
        XCTAssertNil(CallBannerState(BoardFixtures.snapshot("incoming")!, answered: false))
    }

    /// Draws the banner in every designed state. Fails if one is not the designed 344 by 58 points.
    @MainActor
    func testBannerPictures() throws {
        CallAppIcon.usesInstalledIcons = false
        defer { CallAppIcon.usesInstalledIcons = true }
        var long = try XCTUnwrap(BoardFixtures.snapshot("call-zoom-web"))
        long.callTitle = "Quarterly planning with design and growth"
        var muted = try XCTUnwrap(BoardFixtures.snapshot("call"))
        muted.keys.mic = "muted"
        let states: [(Snapshot, answered: Bool, pointedAt: Bool)] = [
            (muted, false, false), (BoardFixtures.snapshot("call-muted")!, false, false), (long, false, false),
            (BoardFixtures.snapshot("call-iphone")!, true, false), (muted, false, true),
        ]
        let models = try states.map { snapshot, answered, pointedAt in
            let model = CallBannerModel(state: try XCTUnwrap(CallBannerState(snapshot, answered: answered)))
            model.pointedAt = pointedAt
            return model
        }
        for model in models {
            let size = NSHostingView(rootView: CallBannerView(model: model)).fittingSize
            XCTAssertEqual(size.width - CallBannerView.margin * 2, 344, accuracy: 0.5, model.state.title)
            XCTAssertEqual(size.height - CallBannerView.margin * 2, 58, accuracy: 0.5, model.state.title)
        }

        guard let folder = ProcessInfo.processInfo.environment["SWITCHY_SHOTS_DIR"] else { return }
        let host = NSHostingView(rootView: VStack(spacing: 12) {
            ForEach(models.indices, id: \.self) { CallBannerView(model: models[$0]) }
        }.padding(20).background(Color(hex: 0x24425F)))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFront(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        window.close()
        let url = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: url.appendingPathComponent("CallBanner.png"))
    }
}
