import AppKit
import Combine
import SwiftUI

enum CompanionWindow: String {
    case setup
    case main
}

struct SetupStatus {
    var daemon = false
    var appAccessibility = false
    var watcherAccessibility = false
    var calendar = false
    var extensionConnected = false
    var plugin = false

    var accessibilityReady: Bool { watcherAccessibility }
    var requiredComplete: Bool {
        daemon && accessibilityReady && calendar && extensionConnected && plugin
    }
}

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    let client = BridgeClient()
    /// Replaced in tests so countdowns and times stay the same.
    var clock: () -> Date = { Date() }
    var screenHeight: () -> CGFloat = { NSScreen.main?.visibleFrame.height ?? 900 }
    @Published var setup = SetupStatus()
    @Published var visibleWindow: CompanionWindow = .setup

    private var window: NSWindow?
    private var pollTimer: Timer?
    private var started = false
    private var cancellables = Set<AnyCancellable>()
    private var lastWatcherCheck = Date.distantPast
    private var cachedWatcherAccessibility: Bool?
    private var launchDecisionPending = false

    func start() {
        guard !started else { return }
        started = true
        client.start()
        CalendarSync.shared.start()
        client.objectWillChange
            .sink { [weak self] _ in
                Task { @MainActor in self?.refreshSetup() }
            }
            .store(in: &cancellables)
        refreshSetup()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshSetup()
            }
        }
    }

    func refreshSetup() {
        var next = SetupStatus()
        next.daemon = client.connected
        next.appAccessibility = SetupPaths.appAccessibilityTrusted(prompt: false)
        if Date().timeIntervalSince(lastWatcherCheck) > 1.5 {
            cachedWatcherAccessibility = SetupPaths.watcherAccessibilityTrusted()
            lastWatcherCheck = Date()
        }
        if let liveWatcher = cachedWatcherAccessibility {
            next.watcherAccessibility = liveWatcher
        } else {
            next.watcherAccessibility = client.snapshot?.health.accessibility == true
        }
        next.calendar = CalendarSync.shared.authorized
        next.extensionConnected = client.snapshot?.health.extensionConnected == true
        next.plugin = client.snapshot?.health.plugin == true
        setup = next
        if launchDecisionPending && client.connected {
            launchDecisionPending = false
            show(setup.requiredComplete ? .main : .setup)
        }
    }

    func presentLaunchWindow() {
        start()
        refreshSetup()
        if !client.connected {
            launchDecisionPending = true
            show(.setup)
            return
        }
        launchDecisionPending = false
        show(setup.requiredComplete ? .main : .setup)
    }

    func showSetup() {
        show(.setup)
    }

    func showMain() {
        show(.main)
    }

    private func show(_ kind: CompanionWindow) {
        visibleWindow = kind
        let root: AnyView = kind == .setup
            ? AnyView(SetupView(model: self))
            : AnyView(MainWindowView(model: self))
        let hosting = NSHostingController(rootView: root)
        if window == nil {
            let created = NSWindow(contentViewController: hosting)
            created.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            created.isReleasedWhenClosed = false
            created.title = kind == .setup ? "Set up Switchy" : "Switchy"
            created.setContentSize(NSSize(width: kind == .setup ? 560 : 380, height: kind == .setup ? 720 : 700))
            created.minSize = NSSize(width: kind == .setup ? 540 : 360, height: kind == .setup ? 640 : 620)
            created.center()
            window = created
        } else {
            window?.contentViewController = hosting
            window?.title = kind == .setup ? "Set up Switchy" : "Switchy"
            window?.minSize = NSSize(width: kind == .setup ? 540 : 360, height: kind == .setup ? 640 : 620)
            window?.setContentSize(NSSize(width: kind == .setup ? 560 : 380, height: kind == .setup ? 720 : 700))
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }
}
