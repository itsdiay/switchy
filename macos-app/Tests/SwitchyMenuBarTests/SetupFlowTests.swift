import XCTest
@testable import SwitchyMenuBar

final class SetupFlowTests: XCTestCase {
    func testWalksThroughEveryStepAndStopsAtTheEnds() {
        var flow = SetupFlow()
        flow.move(-1)
        XCTAssertEqual(flow.step, .welcome)
        for item in SetupItem.allCases {
            flow.move(1)
            XCTAssertEqual(flow.step, .item(item))
        }
        flow.move(1)
        flow.move(1)
        XCTAssertEqual(flow.step, .done)
    }

    func testAStepTicksItselfOffAndNoticesWhenItIsLost() {
        var flow = SetupFlow(at: .item(.access))
        flow.phase = .waiting
        flow.update(.init())
        XCTAssertEqual(flow.phase, .waiting)
        flow.update(.init(working: [.access]))
        XCTAssertEqual(flow.phase, .ok)
        XCTAssertEqual(flow.page.primary, "Continue")
        XCTAssertNil(flow.page.skip)
        flow.update(.init())
        XCTAssertEqual(flow.phase, .ask)
    }

    func testCalendarAnswers() {
        var flow = SetupFlow(at: .item(.calendar))
        flow.phase = .waiting
        flow.update(.init())
        XCTAssertEqual(flow.phase, .waiting)
        flow.update(.init(calendarDenied: true))
        XCTAssertEqual(flow.phase, .denied)
        flow.update(.init(working: [.calendar]))
        XCTAssertEqual(flow.phase, .ok)
    }

    func testStreamDeckAppInstalledDuringSetup() {
        var flow = SetupFlow(at: .item(.deck), facts: .init(streamDeckInstalled: false))
        XCTAssertEqual(flow.phase, .missing)
        XCTAssertEqual(flow.page.skip, "I don’t have one")
        flow.update(.init(streamDeckInstalled: true))
        XCTAssertEqual(flow.phase, .ask)
        flow.phase = .waiting
        flow.update(.init(streamDeckInstalled: true))
        XCTAssertEqual(flow.phase, .waiting)
    }

    func testAStepOpenedFromTheListGoesBackToIt() {
        for by in [1, -1] {
            var flow = SetupFlow(at: .review)
            flow.open(.calendar, from: .review)
            XCTAssertEqual(flow.step, .item(.calendar))
            flow.move(by)
            XCTAssertEqual(flow.step, .review)
        }
    }

    func testReturnsToTheSameStepAfterTheServiceRestarts() {
        var flow = SetupFlow(at: .item(.browser))
        flow.serviceStopped()
        flow.phase = .waiting
        flow.serviceStopped()
        XCTAssertEqual(flow.page.status, "Starting Switchy")
        XCTAssertNil(flow.page.primary)
        flow.update(.init())
        XCTAssertEqual(flow.step, .item(.browser))
    }

    func testReviewNamesWhatWasLost() {
        let all = Set(SetupItem.allCases)
        func title(without lost: Set<SetupItem>) -> String {
            SetupFlow(at: .review, facts: .init(working: all.subtracting(lost))).page.title
        }
        XCTAssertEqual(title(without: []), "Everything is working")
        XCTAssertEqual(title(without: [.access, .deck]), "Accessibility was turned off")
        XCTAssertEqual(title(without: [.calendar]), "Calendar was turned off")
        XCTAssertEqual(title(without: [.deck]), "Some parts aren’t connected")
    }

    func testSettingsHintFollowsOnlyAPermissionStillWaiting() {
        var access = SetupFlow(at: .item(.access))
        access.phase = .waiting
        XCTAssertEqual(SetupWizard.settingsHintItem(flow: access, asked: true), .access)
        XCTAssertNil(SetupWizard.settingsHintItem(flow: access, asked: false))

        access.update(.init(working: [.access]))
        XCTAssertEqual(access.phase, .ok)
        XCTAssertNil(SetupWizard.settingsHintItem(flow: access, asked: true))

        var calendar = SetupFlow(at: .item(.calendar), facts: .init(calendarDenied: true))
        XCTAssertEqual(calendar.phase, .denied)
        XCTAssertEqual(SetupWizard.settingsHintItem(flow: calendar, asked: true), .calendar)
        calendar.update(.init(working: [.calendar]))
        XCTAssertNil(SetupWizard.settingsHintItem(flow: calendar, asked: true))

        var next = SetupFlow(at: .item(.access), facts: .init(working: [.access]))
        next.phase = .ok
        next.move(1)
        XCTAssertEqual(next.step, .item(.calendar))
        XCTAssertNil(SetupWizard.settingsHintItem(flow: next, asked: false))
        next.move(1)
        next.move(1)
        next.move(1)
        XCTAssertEqual(next.step, .done)
        XCTAssertNil(SetupWizard.settingsHintItem(flow: next, asked: true))

        let review = SetupFlow(at: .review)
        XCTAssertNil(SetupWizard.settingsHintItem(flow: review, asked: true))
    }
}
