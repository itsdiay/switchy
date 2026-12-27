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
        XCTAssertEqual(state("free") { $0.micMode = "call"; $0.keys.camera = "off"; $0.cameraOff = true }.cameraDetail, "Off")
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
        XCTAssertEqual(result.health.compactMap(\.fix), [.calendar, .access])
        XCTAssertEqual(result.context, "Allow Calendar to see your meetings")
    }

    func testTheStatusRowSumsUpTheFourParts() {
        XCTAssertEqual(state("free").summary, "All systems ready")
        XCTAssertEqual(state("free").summaryDot, .good)
        XCTAssertEqual(state("noext").summary, "1 item needs attention")
        XCTAssertEqual(state("noext").summaryDot, .waiting)
        XCTAssertEqual(state("setup").summary, "4 items need attention")
        XCTAssertEqual(state("offline").summary, "Status unavailable")
        XCTAssertEqual(state("offline").attention, 0)
        XCTAssertEqual(state("noext").problems().map(\.name), ["Browser extension"])
        XCTAssertEqual(state("setup").problems(without: [.deck, .calendar]).map(\.item), [.browser, .access])
    }

    func testDetectedAppsAndTabs() {
        let ready = state("ready")
        XCTAssertEqual(ready.openApps, [.slack, .whatsapp, .meet])
        XCTAssertNil(ready.openAppsText)
        XCTAssertEqual(ready.apps.map(\.title), ["Slack", "WhatsApp"])
        XCTAssertEqual(ready.tabs.map(\.status), [.lobby])
        XCTAssertNil(ready.detectedNote)
        XCTAssertEqual(state("incoming").apps.first?.status, .incoming)
        XCTAssertEqual(state("call").openApps, [.meet, .slack, .whatsapp])
        XCTAssertEqual(state("four").openApps, [.slack, .zoom, .whatsapp, .meet])
        XCTAssertNil(state("four").openAppsText)
        XCTAssertEqual(state("many").openAppsText, "8 apps open")
        XCTAssertEqual(state("none").openAppsText, "None open")
        XCTAssertEqual(state("none").detectedNote, "No call apps or tabs detected")
        XCTAssertEqual(state("noext").detectedNote, "Connect the browser extension to see call tabs.")
        XCTAssertEqual(state("offline").openAppsText, "Unknown")
        // An older background service sends no list.
        XCTAssertEqual(state("free") { $0.detected = nil }.openAppsText, "None open")
    }

    func testTwoTabsOfOneAppStayApart() {
        let ids = state("many").tabs.map(\.id)
        XCTAssertEqual(ids.prefix(2), ["tab-meet", "tab-meet-2"])
        XCTAssertEqual(Set(ids).count, ids.count)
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

    @MainActor func testAGrowingWindowStaysOnTheScreen() {
        let screen = NSRect(x: 0, y: 70, width: 1024, height: 670)
        func y(_ minY: CGFloat, height: CGFloat) -> CGFloat {
            AppModel.origin(of: NSRect(x: 300, y: minY, width: 340, height: height), keptIn: screen).y
        }
        XCTAssertEqual(y(200, height: 300), 200)
        XCTAssertEqual(y(-90, height: 600), 70)
        // Too tall to fit: the title bar stays in reach.
        XCTAssertEqual(y(-90, height: 700), 40)
    }
}
