import Foundation

/// What the popover says for a snapshot. Kept apart from the views so it can be tested.
struct PopoverState: Equatable {
    enum Phase: Equatable { case notRunning, idle, incoming, inCall }
    enum CallTile: Equatable { case join, start, answer, leave }
    enum Dot: Equatable { case good, waiting, problem, unknown }

    struct HealthRow: Equatable, Identifiable {
        var item: SetupItem
        var glyph: Glyph
        var name: String
        var text: String
        var dot: Dot
        var fix: SetupItem?
        var id: String { name }
    }

    enum DetectedStatus: String {
        case idle, lobby, incoming
        case inCall = "in-call"

        var title: String {
            switch self {
            case .idle: return "Idle"
            case .lobby: return "Lobby"
            case .incoming: return "Incoming"
            case .inCall: return "In call"
            }
        }
    }

    struct DetectedRow: Equatable, Identifiable {
        var id: String
        var app: CallApp
        var title: String
        var detail: String?
        var status: DetectedStatus
        var tabId: Int?
    }

    var phase: Phase
    var app: CallApp
    var status: String
    var appName = ""
    var elapsed = ""
    var callTile: CallTile
    var callDetail: String
    var mic: String
    /// "start" while idle: the mic key shows how the next call will start.
    var micMode = "call"
    var camera: String
    /// Outside a call the camera control chooses how the next call starts.
    var cameraDetail: String
    var context: String
    var contextDetail = ""
    var health: [HealthRow]
    var apps: [DetectedRow] = []
    var tabs: [DetectedRow] = []
    /// Said under the lists, or on its own when nothing is open.
    var detectedNote: String?

    var attention: Int { problems().count }

    /// The parts that need attention, without those the person chose to go without.
    func problems(without skipped: Set<SetupItem> = []) -> [HealthRow] {
        health.filter { $0.dot == .problem && !skipped.contains($0.item) }
    }

    var summary: String {
        if phase == .notRunning { return "Status unavailable" }
        switch attention {
        case 0: return "All systems ready"
        case 1: return "1 item needs attention"
        default: return "\(attention) items need attention"
        }
    }

    var summaryDot: Dot { phase == .notRunning ? .unknown : attention > 0 ? .waiting : .good }

    /// Every app that is open on the Mac or in a browser tab, once. Those in a call or ringing come first.
    var openApps: [CallApp] {
        var seen: Set<CallApp> = []
        let open = (apps + tabs).map(\.app).filter { seen.insert($0).inserted }
        return open.filter(isBusy) + open.filter { !isBusy($0) }
    }

    func isBusy(_ app: CallApp) -> Bool {
        (apps + tabs).contains { $0.app == app && ($0.status == .inCall || $0.status == .incoming) }
    }

    /// Said in place of the icons when there are none, or too many to show.
    var openAppsText: String? {
        if phase == .notRunning { return "Unknown" }
        switch openApps.count {
        case 0: return "None open"
        case 1...4: return nil
        default: return "\(openApps.count) apps open"
        }
    }

    init(snapshot: Snapshot?, connected: Bool, now: Date) {
        guard connected, let snapshot else {
            phase = .notRunning
            app = .meet
            status = "Switchy isn’t running"
            callTile = .join
            callDetail = "Offline"
            mic = "unmuted"
            camera = "idle"
            cameraDetail = "Offline"
            context = "Trying to reconnect"
            health = [
                HealthRow(item: .deck, glyph: .streamDeck, name: "Stream Deck plugin", text: "Unknown", dot: .unknown),
                HealthRow(item: .browser, glyph: .extensionPiece, name: "Browser extension", text: "Unknown", dot: .unknown),
                HealthRow(item: .calendar, glyph: .calendarLine, name: "Calendar", text: "Unknown", dot: .unknown),
                HealthRow(item: .access, glyph: .accessibility, name: "Accessibility", text: "Unknown", dot: .unknown),
            ]
            detectedNote = "Switchy isn’t running"
            return
        }

        let settings = snapshot.settings
        let iphone = snapshot.via == "iphone"
        let callApp = CallApp(rawValue: snapshot.incoming?.app ?? snapshot.source) ?? .meet
        let callName = iphone ? "iPhone call" : callApp.callTitle
        let callTitle = snapshot.callTitle.flatMap { $0.isEmpty ? nil : $0 } ?? callName
        mic = snapshot.keys.mic
        micMode = snapshot.micMode
        camera = snapshot.keys.camera
        let cameraOff = camera == "off"
        if camera == "idle" {
            cameraDetail = "Unavailable"
        } else if snapshot.status == "in-call" || snapshot.micMode == "call" {
            cameraDetail = cameraOff ? "Off" : "On"
        } else {
            cameraDetail = cameraOff ? "Starts off" : "Starts on"
        }

        switch snapshot.status {
        case "incoming":
            phase = .incoming
            app = callApp
            status = "Incoming call"
            appName = callName
            callTile = .answer
            callDetail = iphone ? callName : callApp.tileTitle
            context = callTitle
            contextDetail = "is calling"
        case "in-call":
            phase = .inCall
            app = callApp
            status = "In call"
            appName = callName
            elapsed = Self.clock(snapshot, now: now)
            callTile = .leave
            callDetail = iphone ? "call" : callApp.leaveNoun
            context = callTitle
            if let end = snapshot.callEndsAt { contextDetail = "until \(Self.time(end))" }
        default:
            phase = .idle
            app = CallApp(rawValue: settings.defaultCallApp) ?? .meet
            status = "No active call"
            if let meeting = snapshot.nextMeeting, snapshot.keys.smartCall == "join" {
                callTile = .join
                callDetail = Self.countdown(to: meeting.startMs, now: now)
                context = meeting.title
                contextDetail = Self.time(meeting.startMs)
            } else {
                // The Join test scene has no meeting to describe.
                callTile = snapshot.keys.smartCall == "join" ? .join : .start
                callDetail = callTile == .join ? "meeting" : app.tileTitle
                if !settings.sources.calendar {
                    context = "Join before a meeting is off"
                } else if !snapshot.health.calendar {
                    context = "Allow Calendar to see your meetings"
                } else {
                    context = "No meeting in the next \(settings.calendarLookaheadMinutes) min"
                }
            }
        }

        var tab: String?
        if snapshot.status == "in-call", snapshot.callLocation == "web" {
            switch callApp {
            case .meet: tab = "Meet tab"
            case .zoom: tab = "Zoom tab"
            case .teams: tab = "Teams tab"
            default: break
            }
        }
        let checks = snapshot.health
        health = [
            HealthRow(item: .deck, glyph: .streamDeck, name: "Stream Deck plugin",
                      text: checks.plugin ? "Connected" : "Disconnected", dot: checks.plugin ? .good : .problem),
            HealthRow(item: .browser, glyph: .extensionPiece, name: "Browser extension",
                      text: tab ?? (checks.extensionConnected ? "Installed" : "Not connected"),
                      dot: tab != nil || checks.extensionConnected ? .good : .problem),
            HealthRow(item: .calendar, glyph: .calendarLine, name: "Calendar", text: checks.calendar ? "Granted" : "Needs permission",
                      dot: checks.calendar ? .good : .problem, fix: checks.calendar ? nil : .calendar),
            HealthRow(item: .access, glyph: .accessibility, name: "Accessibility", text: checks.accessibility ? "Granted" : "Needs permission",
                      dot: checks.accessibility ? .good : .problem, fix: checks.accessibility ? nil : .access),
        ]

        apps = (snapshot.detected?.apps ?? []).compactMap { item in
            guard let app = CallApp(rawValue: item.app) else { return nil }
            return DetectedRow(
                id: "app-\(app.rawValue)", app: app, title: app == .teams ? "Teams" : app.title,
                status: DetectedStatus(rawValue: item.status) ?? .idle
            )
        }
        var seen: Set<CallApp> = []
        tabs = (snapshot.detected?.tabs ?? []).compactMap { item in
            guard let app = CallApp(rawValue: item.app) else { return nil }
            let first = seen.insert(app).inserted
            return DetectedRow(
                id: "tab-\(app.rawValue)" + (first ? "" : "-\(item.tabId)"), app: app, title: item.title,
                detail: app == .zoom ? "Zoom Web" : app == .teams ? "Teams Web" : app.title,
                status: DetectedStatus(rawValue: item.status) ?? .idle, tabId: item.tabId
            )
        }
        if !checks.extensionConnected {
            detectedNote = "Connect the browser extension to see call tabs."
        } else if apps.isEmpty && tabs.isEmpty {
            detectedNote = "No call apps or tabs detected"
        }
    }

    private static func clock(_ snapshot: Snapshot, now: Date) -> String {
        let milliseconds = snapshot.startedAt.map { now.timeIntervalSince1970 * 1000 - $0 } ?? snapshot.durationMs ?? 0
        let total = max(0, Int(milliseconds / 1000))
        let tail = String(format: "%02d", total % 60)
        guard total >= 3600 else { return "\(total / 60):\(tail)" }
        return "\(total / 3600):\(String(format: "%02d", total / 60 % 60)):\(tail)"
    }

    private static func countdown(to startMs: Double, now: Date) -> String {
        let minutes = Int(((startMs / 1000 - now.timeIntervalSince1970) / 60).rounded(.up))
        return minutes > 0 ? "in \(minutes) min" : "now"
    }

    private static func time(_ milliseconds: Double) -> String {
        Date(timeIntervalSince1970: milliseconds / 1000).formatted(date: .omitted, time: .shortened)
    }
}

/// The four tabs under "Test key states" and the preview scenes behind them.
enum KeyTest: String, CaseIterable, Identifiable {
    case start, idle, incoming, active

    var id: String { rawValue }

    var title: String {
        switch self {
        case .start: return "Start"
        case .idle: return "Join"
        case .incoming: return "Incoming"
        case .active: return "In call"
        }
    }

    private var scenes: [String] {
        switch self {
        case .start: return ["start"]
        case .idle: return ["idle"]
        case .incoming:
            return ["incoming-facetime", "incoming-iphone", "incoming-meet", "incoming-zoom", "incoming-teams",
                    "incoming-slack", "incoming-discord", "incoming-telegram", "incoming-whatsapp"]
        case .active: return ["meet-live", "meet-muted"]
        }
    }

    /// Pressing the selected tab again steps through its scenes.
    func scene(after current: String?) -> String {
        guard let current, let index = scenes.firstIndex(of: current) else { return scenes[0] }
        return scenes[(index + 1) % scenes.count]
    }

    static func showing(_ state: PopoverState) -> KeyTest? {
        switch state.phase {
        case .notRunning: return nil
        case .incoming: return .incoming
        case .inCall: return .active
        case .idle: return state.callTile == .join ? .idle : .start
        }
    }
}
