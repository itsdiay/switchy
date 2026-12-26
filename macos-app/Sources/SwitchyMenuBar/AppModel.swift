import AppKit
import Combine
import EventKit
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    let client = BridgeClient()
    /// Replaced in tests so countdowns and times stay the same.
    var clock: () -> Date = { Date() }
    var screenHeight: () -> CGFloat = { NSScreen.main?.visibleFrame.height ?? 900 }

    private enum Content { case setup, main }

    private let watcher = AppWatcher()
    private let calendar = CalendarReader()
    private var wizard: SetupWizard?
    private var window: NSWindow?
    private var windowClosed: AnyCancellable?
    private var pollTimer: Timer?
    private var started = false
    private var cancellables = Set<AnyCancellable>()
    private var wasTrusted = false
    private var lastCalendarSend = Date.distantPast
    private var calendarWasAllowed = false
    private var lastConnected = Date()
    private var launchDecisionPending = false

    func start() {
        guard !started else { return }
        started = true
        lastConnected = Date()
        wasTrusted = SetupPaths.appAccessibilityTrusted(prompt: false)
        client.onConnect = { [weak self] in self?.sendCalendar() }
        client.start()
        watcher.start()
        NotificationCenter.default.publisher(for: .EKEventStoreChanged)
            .debounce(for: .seconds(1), scheduler: RunLoop.main)
            .sink { [weak self] _ in Task { @MainActor in self?.sendCalendar() } }
            .store(in: &cancellables)
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()
    }

    private func sendCalendar() {
        lastCalendarSend = Date()
        if let feed = calendar.feed() { client.send(state: feed, type: "calendar.state") }
    }

    func askForCalendar() {
        Task {
            await calendar.ask()
            sendCalendar()
            refresh()
        }
    }

    private func refresh() {
        let trusted = SetupPaths.appAccessibilityTrusted(prompt: false)
        if trusted != wasTrusted {
            wasTrusted = trusted
            watcher.restart()
        }
        // Calendar can also be switched on or off in System Settings, which sends no notice.
        if Date().timeIntervalSince(lastCalendarSend) > 60 || (calendar.access == .allowed) != calendarWasAllowed {
            calendarWasAllowed = calendar.access == .allowed
            sendCalendar()
        }

        let running = client.connected && client.snapshot != nil
        if running { lastConnected = Date() }
        let stopped = Date().timeIntervalSince(lastConnected) > 3
        if launchDecisionPending, running || stopped {
            launchDecisionPending = false
            showLaunchWindow()
        }
        if let wizard, running || stopped { wizard.refresh(facts(), running: running) }
    }

    // MARK: Setup

    private func facts() -> SetupFlow.Facts {
        let health = client.snapshot?.health
        var facts = SetupFlow.Facts()
        if health?.accessibility == true { facts.working.insert(.access) }
        if health?.calendar == true { facts.working.insert(.calendar) }
        if health?.extensionConnected == true { facts.working.insert(.browser) }
        if health?.plugin == true { facts.working.insert(.deck) }
        facts.calendarDenied = calendar.access == .denied
        facts.streamDeckInstalled = SetupPaths.streamDeckApp != nil
        return facts
    }

    /// Permissions that worked when setup was last finished. Losing one brings setup back.
    private var finishedWith: [String]? {
        get { UserDefaults.standard.stringArray(forKey: "setupFinishedWith") }
        set { UserDefaults.standard.set(newValue, forKey: "setupFinishedWith") }
    }

    func finishSetup() {
        finishedWith = facts().working.map(\.rawValue)
        window?.close()
    }

    func presentLaunchWindow() {
        start()
        // Give the background service a moment to answer before deciding what to show.
        launchDecisionPending = true
        refresh()
    }

    private func showLaunchWindow() {
        var facts = facts()
        // The helper needs a second to start before it reports the permission as working.
        if wasTrusted { facts.working.insert(.access) }
        if calendar.access == .allowed { facts.working.insert(.calendar) }
        if let finishedWith {
            let lost = finishedWith.compactMap(SetupItem.init).filter { $0.isPermission && !facts.working.contains($0) }
            if lost.isEmpty, client.connected { show(.main) } else { showSetup(SetupFlow(at: .review, facts: facts)) }
        } else if facts.working.count == SetupItem.allCases.count {
            finishedWith = facts.working.map(\.rawValue)
            show(.main)
        } else {
            showSetup(SetupFlow(facts: facts))
        }
    }

    func showSetup() {
        showSetup(SetupFlow(at: .review, facts: facts()))
    }

    func showSetup(for item: SetupItem) {
        var flow = SetupFlow(at: .review, facts: facts())
        flow.open(item, from: .review)
        showSetup(flow)
    }

    private func showSetup(_ start: SetupFlow) {
        var flow = start
        flow.browser = .suggested(for: client.snapshot?.settings.browserApp)
        wizard = SetupWizard(model: self, flow: flow)
        show(.setup)
        refresh()
    }

    // MARK: Window

    private func show(_ content: Content) {
        let isNew = window == nil
        let window = self.window ?? makeWindow()
        self.window = window
        if let wizard, content == .setup {
            window.title = "Set up Switchy"
            host(SetupView(wizard: wizard), in: window)
        } else {
            wizard?.close()
            wizard = nil
            window.title = "Switchy"
            host(MainWindowView(model: self), in: window)
        }
        if isNew { window.center() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: SetupView.size),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        windowClosed = NotificationCenter.default.publisher(for: NSWindow.willCloseNotification, object: window)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.wizard?.close()
                    self?.wizard = nil
                }
            }
        return window
    }

    private func host(_ view: some View, in window: NSWindow) {
        let hosting = NSHostingController(rootView: view)
        // The views leave room for the title bar themselves, so the window can be exactly their size.
        hosting.safeAreaRegions = []
        hosting.sizingOptions = .preferredContentSize
        window.contentViewController = hosting
    }
}
