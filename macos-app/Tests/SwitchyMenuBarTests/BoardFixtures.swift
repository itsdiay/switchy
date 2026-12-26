import Foundation
@testable import SwitchyMenuBar

/// The sample states behind the design boards, as daemon snapshots. Names and times match `fixtures.json`.
enum BoardFixtures {
    /// 2:22 PM, eight minutes before the sample meeting.
    static let now = Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: 14, minute: 22))!

    private static func at(_ hour: Int, _ minute: Int) -> Double {
        Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: hour, minute: minute))!
            .timeIntervalSince1970 * 1000
    }

    static func snapshot(_ scenario: String) -> Snapshot? {
        var snapshot = idle()
        switch scenario {
        case "offline":
            return nil
        case "free":
            break
        case "ready":
            snapshot.nextMeeting = MeetingState(
                id: "1", title: "Design review", startMs: at(14, 30), endMs: at(15, 0),
                calendar: "Work", url: "", provider: "meet"
            )
            snapshot.keys.smartCall = "join"
            snapshot.detected = detected(tab: ("meet", "Design review", "lobby"))
        case "noext":
            snapshot.health.extensionConnected = false
            snapshot.detected?.tabs = []
        case "none":
            snapshot.detected = DetectedState(apps: [], tabs: [])
        case "four":
            snapshot.detected?.apps = ["slack", "zoom", "whatsapp"].map { .init(app: $0, status: "idle") }
            snapshot.detected?.tabs.append(.init(tabId: 2, app: "zoom", title: "Zoom", status: "idle"))
        case "many":
            snapshot.detected = DetectedState(
                apps: ["facetime", "slack", "zoom", "discord", "telegram", "whatsapp", "teams"].map { .init(app: $0, status: "idle") },
                tabs: (1...14).map { .init(tabId: $0, app: "meet", title: "A weekly sync with quite a long name, number \($0)", status: "idle") }
            )
        case "free-zoom":
            snapshot.settings.defaultCallApp = "zoom"
        case "setup":
            snapshot.health = health(ready: false)
        case "sysmuted":
            snapshot.nextMeeting = MeetingState(
                id: "1", title: "Design review", startMs: at(14, 30), endMs: at(15, 0),
                calendar: "Work", url: "", provider: "meet"
            )
            snapshot.micMuted = true
            snapshot.keys = KeyStates(mic: "system-muted", camera: "idle", smartCall: "join")
        case "call":
            call(&snapshot, app: "meet", title: "Weekly sync", seconds: 1453, web: true)
            snapshot.callEndsAt = at(14, 30)
        case "call-zoom-web":
            call(&snapshot, app: "zoom", title: "Weekly sync", seconds: 754, web: true)
            snapshot.callEndsAt = at(14, 30)
        case "call-iphone":
            call(&snapshot, app: "facetime", title: "Maya Chen", seconds: 96, web: false)
            snapshot.via = "iphone"
            snapshot.keys.camera = "idle"
            snapshot.cameraAvailable = false
        case "call-muted":
            call(&snapshot, app: "slack", title: "#design", seconds: 312, web: false)
            snapshot.keys = KeyStates(mic: "muted", camera: "off", smartCall: "leave")
        case "incoming", "incoming-iphone":
            incoming(&snapshot, app: "facetime")
            if scenario == "incoming-iphone" { snapshot.via = "iphone" }
        default:
            guard scenario.hasPrefix("incoming-") else { fatalError("No fixture for \(scenario)") }
            incoming(&snapshot, app: String(scenario.dropFirst("incoming-".count)))
        }
        return snapshot
    }

    private static func health(ready: Bool) -> HealthState {
        HealthState(daemon: true, plugin: ready, extensionConnected: ready, accessibility: ready, calendar: ready, watcher: true)
    }

    private static func idle() -> Snapshot {
        Snapshot(
            status: "idle", source: "system", appLabel: "System Mic", micMuted: false, cameraOff: true,
            cameraAvailable: false, micMode: "system", smartCall: "start",
            keys: KeyStates(mic: "unmuted", camera: "idle", smartCall: "start"),
            health: health(ready: true),
            settings: SettingsState(
                sources: .allEnabled, calendarLookaheadMinutes: 15, browserApp: "Dia",
                defaultCallApp: "meet", previewKeyStates: false, previewScene: "idle"
            ),
            detected: detected(tab: ("meet", "Google Meet", "idle")), preview: false, updatedAt: 0
        )
    }

    private static func detected(ringing: String? = nil, tab: (app: String, title: String, status: String)) -> DetectedState {
        var apps = ["slack", "whatsapp"].map { DetectedState.App(app: $0, status: "idle") }
        if let ringing { apps.insert(.init(app: ringing, status: "incoming"), at: 0) }
        return DetectedState(apps: apps, tabs: [.init(tabId: 1, app: tab.app, title: tab.title, status: tab.status)])
    }

    private static func call(_ snapshot: inout Snapshot, app: String, title: String, seconds: Double, web: Bool) {
        snapshot.status = "in-call"
        snapshot.source = app
        snapshot.callTitle = title
        snapshot.callLocation = web ? "web" : "desktop"
        if web { snapshot.detected = detected(tab: (app, title, "in-call")) }
        snapshot.durationMs = seconds * 1000
        snapshot.cameraAvailable = true
        snapshot.keys = KeyStates(mic: "unmuted", camera: "on", smartCall: "leave")
    }

    private static func incoming(_ snapshot: inout Snapshot, app: String) {
        snapshot.status = "incoming"
        snapshot.source = app
        snapshot.callTitle = "Maya Chen"
        snapshot.incoming = IncomingState(app: app, label: app)
        snapshot.detected = detected(ringing: app, tab: ("meet", "Design review", "lobby"))
        snapshot.keys.smartCall = "answer"
    }
}
