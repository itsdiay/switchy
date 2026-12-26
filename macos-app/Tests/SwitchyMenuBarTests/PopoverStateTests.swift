import XCTest
@testable import SwitchyMenuBar

final class PopoverStateTests: XCTestCase {
    private func state(_ scenario: String, change: (inout Snapshot) -> Void = { _ in }) -> PopoverState {
        var snapshot = BoardFixtures.snapshot(scenario)
        if snapshot != nil { change(&snapshot!) }
        return PopoverState(snapshot: snapshot, connected: snapshot != nil, now: BoardFixtures.now)
    }

    func testJoinCountsDownToTheMeeting() {
        let result = state("sysmuted")
        XCTAssertEqual(result.callTile, .join)
        XCTAssertEqual(result.callDetail, "in 8 min")
        XCTAssertEqual(result.context, "Design review")
    }

    func testStartNamesTheDefaultApp() {
        XCTAssertEqual(state("free").callTile, .start)
        XCTAssertEqual(state("free").callDetail, "Google Meet")
        XCTAssertEqual(state("free").context, "No meeting in the next 15 min")
        XCTAssertEqual(state("free-zoom").callDetail, "Zoom")
    }

    func testIPhoneCallIsNamedAndHasNoCamera() {
        XCTAssertEqual(state("incoming-iphone").appName, "iPhone call")
        XCTAssertEqual(state("call-iphone").callDetail, "call")
        XCTAssertEqual(state("call-iphone").camera, "idle")
    }

    func testCameraOutsideACallSaysHowTheNextOneStarts() {
        XCTAssertEqual(state("free") { $0.keys.camera = "on" }.cameraDetail, "Starts on")
        XCTAssertEqual(state("incoming") { $0.keys.camera = "off" }.cameraDetail, "Starts off")
        XCTAssertEqual(state("call").cameraDetail, "On")
        XCTAssertEqual(state("call-iphone").cameraDetail, "Unavailable")
    }

    func testExtensionRowNamesTheTabOnlyForWebCalls() {
        XCTAssertEqual(state("call").health[1].text, "Meet tab")
        XCTAssertEqual(state("call-zoom-web").health[1].text, "Zoom tab")
        let idle = state("call-zoom-web") { $0.callLocation = "desktop" }.health[1]
        XCTAssertEqual(idle.text, "Installed")
        XCTAssertEqual(idle.dot, .good)
        let missing = state("free") { $0.health.extensionConnected = false }.health[1]
        XCTAssertEqual(missing.text, "Not connected")
        XCTAssertEqual(missing.dot, .problem)
    }

    func testMissingPermissionsOfferAFix() {
        let result = state("setup")
        XCTAssertEqual(result.health.compactMap(\.fix), [.calendar, .accessibility])
        XCTAssertEqual(result.context, "Allow Calendar to see your meetings")
    }

    func testLosingTheDaemonHidesTheLastSnapshot() {
        let result = PopoverState(snapshot: BoardFixtures.snapshot("call"), connected: false, now: BoardFixtures.now)
        XCTAssertEqual(result.phase, .notRunning)
        XCTAssertEqual(Set(result.health.map(\.text)), ["Unknown"])
    }

    func testLongCallsShowHours() {
        XCTAssertEqual(state("call").elapsed, "24:13")
        XCTAssertEqual(state("call") { $0.durationMs = 3_727_000 }.elapsed, "1:02:07")
    }

    func testPressingATestTabAgainStepsThroughItsScenes() {
        XCTAssertEqual(KeyTest.incoming.scene(after: nil), "incoming-facetime")
        XCTAssertEqual(KeyTest.incoming.scene(after: "incoming-facetime"), "incoming-iphone")
        XCTAssertEqual(KeyTest.incoming.scene(after: "incoming-whatsapp"), "incoming-facetime")
        XCTAssertEqual(KeyTest.start.scene(after: "meet-live"), "start")
    }

    @MainActor func testSwitchingOffTheDefaultMovesIt() {
        var sources = SourceToggles.allEnabled
        XCTAssertNil(PopoverSettingsView.defaultApp(.meet, after: sources))
        sources.meet = false
        XCTAssertEqual(PopoverSettingsView.defaultApp(.meet, after: sources), .zoom)
        XCTAssertNil(PopoverSettingsView.defaultApp(.slack, after: sources))
    }
}
