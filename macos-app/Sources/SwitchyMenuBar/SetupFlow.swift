import AppKit

enum SetupItem: String, CaseIterable, Identifiable {
    case access, calendar, browser, deck

    var id: String { rawValue }

    var name: String {
        switch self {
        case .access: return "Accessibility"
        case .calendar: return "Calendar"
        case .browser: return "Browser extension"
        case .deck: return "Stream Deck"
        }
    }

    var note: String {
        switch self {
        case .access: return "Answer, mute and leave in Mac apps"
        case .calendar: return "Join your next meeting"
        case .browser: return "Control Meet, Zoom and Teams in a tab"
        case .deck: return "Put your calls on real keys"
        }
    }

    var glyph: Glyph {
        switch self {
        case .access: return .accessibility
        case .calendar: return .calendarLine
        case .browser: return .extensionPiece
        case .deck: return .streamDeck
        }
    }

    /// A permission stays given until someone turns it off. The other two come and go with their apps.
    var isPermission: Bool { self == .access || self == .calendar }
}

enum SetupBrowser: String, CaseIterable, Identifiable {
    case dia = "Dia"
    case chrome = "Google Chrome"
    case arc = "Arc"
    case brave = "Brave"
    case edge = "Microsoft Edge"

    var id: String { rawValue }

    /// The name `open -a` knows, which is what the `browserApp` setting holds.
    var appName: String { self == .brave ? "Brave Browser" : rawValue }

    private var bundleIdentifier: String {
        switch self {
        case .dia: return "company.thebrowser.dia"
        case .chrome: return "com.google.Chrome"
        case .arc: return "company.thebrowser.Browser"
        case .brave: return "com.brave.Browser"
        case .edge: return "com.microsoft.edgemac"
        }
    }

    var installedURL: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) }

    var extensionsPage: URL { URL(string: self == .dia ? "dia://extensions" : "chrome://extensions")! }

    /// The browser Switchy already opens meetings in, or one that is installed.
    static func suggested(for setting: String?) -> SetupBrowser {
        let current = allCases.first { $0.appName == setting } ?? .dia
        return current.installedURL != nil ? current : allCases.first { $0.installedURL != nil } ?? current
    }
}

/// Where setup is and what it says there. Kept apart from the views so it can be tested.
struct SetupFlow: Equatable {
    enum Step: Equatable { case welcome, item(SetupItem), done, review, down }
    enum Phase: Equatable { case ask, waiting, stuck, denied, missing, ok }

    /// What the Mac reports, checked every second.
    struct Facts: Equatable {
        var working: Set<SetupItem> = []
        var calendarDenied = false
        var streamDeckInstalled = true
    }

    private(set) var step: Step = .welcome
    var phase: Phase = .ask
    private(set) var facts = Facts()
    var browser: SetupBrowser = .dia
    var lookaheadMinutes = 15
    var defaultCallApp = CallApp.meet
    /// The list that a single step was opened from.
    private var opener: Step?
    private var beforeDown: Step?

    init(at step: Step = .welcome, facts: Facts = Facts()) {
        self.facts = facts
        enter(step)
    }

    var item: SetupItem? {
        if case .item(let item) = step { return item }
        return nil
    }

    private var allWorking: Bool { facts.working.count == SetupItem.allCases.count }

    // MARK: Moving

    mutating func update(_ facts: Facts) {
        self.facts = facts
        if step == .down {
            enter(beforeDown ?? .welcome)
            return
        }
        guard let item else { return }
        let start = Self.firstPhase(item, facts)
        if start == .ok || phase == .ok {
            phase = start
        } else if item == .calendar, phase != start, phase != .waiting || start == .denied {
            phase = start
        } else if item == .deck, phase == .missing || start == .missing {
            phase = start
        }
    }

    mutating func serviceStopped() {
        guard step != .down else { return }
        beforeDown = step
        enter(.down)
    }

    mutating func open(_ item: SetupItem, from list: Step) {
        opener = list
        enter(.item(item))
    }

    mutating func move(_ by: Int) {
        if let opener {
            self.opener = nil
            enter(opener)
            return
        }
        let order: [Step] = [.welcome] + SetupItem.allCases.map(Step.item) + [.done]
        guard let index = order.firstIndex(of: step) else { return }
        enter(order[min(max(index + by, 0), order.count - 1)])
    }

    private mutating func enter(_ step: Step) {
        self.step = step
        phase = item.map { Self.firstPhase($0, facts) } ?? .ask
    }

    private static func firstPhase(_ item: SetupItem, _ facts: Facts) -> Phase {
        if facts.working.contains(item) { return .ok }
        if item == .calendar && facts.calendarDenied { return .denied }
        if item == .deck && !facts.streamDeckInstalled { return .missing }
        return .ask
    }

    // MARK: Words

    struct Page: Equatable {
        var title: String
        var text = ""
        var steps: [String] = []
        var primary: String?
        var skip: String?
        /// Shown beside a spinner, or a tick once the step works.
        var status: String?
        var help: String?
        var picksBrowser = false
        var dragsExtension = false
    }

    var page: Page {
        switch step {
        case .welcome:
            return Page(title: "Set up Switchy", text: "Four short steps. Skip any you don’t need and come back later.",
                        primary: "Get started")
        case .done:
            return Page(title: "Switchy is ready",
                        text: allWorking ? "It lives in your menu bar, at the top right of the screen."
                            : "It lives in your menu bar. Finish the rest whenever you like.",
                        primary: "Done")
        case .review:
            return reviewPage
        case .down:
            return Page(title: "Switchy isn’t running",
                        text: "Its background service stopped, so setup can’t continue. Your settings are safe.",
                        primary: phase == .waiting ? nil : "Restart Switchy",
                        status: phase == .waiting ? "Starting Switchy" : nil)
        case .item(let item):
            var page = page(for: item)
            if phase == .ok {
                page.primary = "Continue"
            } else if page.skip == nil {
                page.skip = "Not now"
            }
            return page
        }
    }

    private var reviewPage: Page {
        let title: String, text: String
        if allWorking {
            title = "Everything is working"
            text = "Switchy checks these while it runs and tells you if one stops."
        } else if !facts.working.contains(.access) {
            title = "Accessibility was turned off"
            text = "Switchy can’t answer, mute or leave calls in Mac apps until it’s back on."
        } else if !facts.working.contains(.calendar) {
            title = "Calendar was turned off"
            text = "Smart Call can’t join your next meeting until it’s back on."
        } else {
            title = "Some parts aren’t connected"
            text = "Everything else works. Connect the rest whenever you like."
        }
        return Page(title: title, text: text, primary: "Done")
    }

    private func page(for item: SetupItem) -> Page {
        switch (item, phase) {
        case (.access, .waiting):
            return Page(title: "Turn on SwitchyWatcher in the list",
                        text: "System Settings is open at Accessibility. Find SwitchyWatcher, Switchy’s helper, and turn on its switch.",
                        primary: "Open Settings again", status: "Waiting for the switch", help: "It’s already on")
        case (.access, .stuck):
            return Page(title: "Remove SwitchyWatcher, then add it back",
                        text: "macOS sometimes holds on to an older copy of SwitchyWatcher after an update.",
                        steps: ["In the Accessibility list, select SwitchyWatcher and click the minus button.",
                                "Come back here and click Add it again."],
                        primary: "Add it again")
        case (.access, .ok):
            return Page(title: "Your call buttons are ready",
                        text: "Switchy can now answer, mute and leave in your Mac call apps.", status: "Accessibility is on")
        case (.access, _):
            return Page(title: "Let Switchy press call buttons",
                        text: "Answer, mute and leave in FaceTime, Zoom, Slack and other Mac apps. "
                            + "macOS calls this Accessibility. Switchy never records your mic or camera.",
                        primary: "Allow Accessibility")
        case (.calendar, .waiting):
            return Page(title: "Join meetings with one press",
                        text: "Choose Allow Full Access in the macOS message. "
                            + "Switchy only reads your calendar, and it stays on this Mac.",
                        status: "Waiting for your answer")
        case (.calendar, .denied):
            return Page(title: "Calendar is turned off",
                        text: "macOS only asks once, so the switch is now in System Settings. Without it, Smart Call "
                            + "starts a new call in \(defaultCallApp.title) instead of joining your meeting.",
                        primary: "Open Calendar settings")
        case (.calendar, .ok):
            return Page(title: "Your meetings are ready to join",
                        text: "Join appears on your key \(lookaheadMinutes) minutes before a meeting.", status: "Calendar is on")
        case (.calendar, _):
            return Page(title: "Join meetings with one press",
                        text: "Smart Call joins your next meeting when it’s about to start. "
                            + "Switchy only reads your calendar, and it stays on this Mac.",
                        primary: "Allow Calendar")
        case (.browser, .waiting):
            return Page(title: "Drop the extension into \(browser.rawValue)",
                        steps: ["On the Extensions page, turn on Developer mode.", "Drag this folder onto the page."],
                        primary: "Open page again", status: "Waiting for the extension", dragsExtension: true)
        case (.browser, .ok):
            return Page(title: "\(browser.rawValue) is connected",
                        text: "Switchy sees a call as soon as you open one in \(browser.rawValue).", status: "Extension connected")
        case (.browser, _):
            return Page(title: "Control calls in your browser",
                        text: "The Switchy extension works with Google Meet, Zoom and Teams tabs.",
                        primary: "Add to \(browser.rawValue)", picksBrowser: true)
        case (.deck, .missing):
            return Page(title: "The Stream Deck app isn’t installed",
                        text: "Install it from Elgato if you have a Stream Deck. Without one, everything still works from the menu bar.",
                        primary: "Get the app", skip: "I don’t have one")
        case (.deck, .ok):
            return Page(title: "Your keys are ready", text: "The Switchy plugin is talking to your Stream Deck.",
                        status: "Stream Deck connected")
        case (.deck, .waiting):
            return Page(title: "Put your calls on real keys",
                        text: "Drag Smart Call, Mute Mic and Camera from the Switchy group onto your keys.",
                        primary: "Open Stream Deck", status: "Waiting for the Switchy plugin")
        case (.deck, _):
            return Page(title: "Put your calls on real keys",
                        text: "Open Stream Deck and drag Smart Call, Mute Mic and Camera from the Switchy group onto your keys.",
                        primary: "Open Stream Deck")
        }
    }
}
