import AppKit
import Combine
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    let client = BridgeClient()
    /// Replaced in tests so countdowns and times stay the same.
    var clock: () -> Date = { Date() }
    var screenHeight: () -> CGFloat = { NSScreen.main?.visibleFrame.height ?? 900 }

    private enum Content { case setup, main }

    private lazy var callBanner = CallBanner(client: client) { [weak self] in self?.openPopover() }
    private var wizard: SetupWizard?
    private var window: NSWindow?
    private var windowDelegate: SetupWindowDelegate?
    private var windowResized: AnyCancellable?
    private var pollTimer: Timer?
    private var started = false
    private var connectedSince: Date?
    private var lastWatcherCheck = Date.distantPast
    private var restartedForAccess = false
    private var lastConnected = Date()
    private var launchDecisionPending = false

    func start() {
        guard !started else { return }
        started = true
        lastConnected = Date()
        SetupPaths.removeLeftoverPrompt()
        callBanner.start()
        client.start()
        CalendarSync.shared.start()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()
    }

    /// The check is enough for macOS to list SwitchyWatcher, so its own message, which would cover the list, is not needed.
    func askForAccess() {
        restartedForAccess = false
        lastWatcherCheck = Date()
        Task {
            _ = await Task.detached { SetupPaths.watcherAccessibilityTrusted() }.value
            SetupPaths.openSystemSettings("Privacy_Accessibility")
        }
    }

    func askForCalendar() {
        CalendarSync.shared.requestAccess { [weak self] _ in self?.refresh() }
    }

    private func refresh() {
        let running = client.connected && client.snapshot != nil
        if running {
            lastConnected = Date()
            connectedSince = connectedSince ?? Date()
            rememberWhatWorks()
        } else {
            connectedSince = nil
        }
        let stopped = Date().timeIntervalSince(lastConnected) > 3
        // A service that just started needs a moment before it knows about Accessibility.
        let settled = client.snapshot?.health.accessibility == true
            || connectedSince.map { Date().timeIntervalSince($0) > 2 } ?? false
        if launchDecisionPending, running && settled || stopped {
            launchDecisionPending = false
            showLaunchWindow()
        }
        if let wizard {
            if running || stopped {
                wizard.refresh(facts(), running: running)
                if running, wizard.flow.item == .access, wizard.flow.phase == .waiting { checkWatcher() }
            } else {
                wizard.syncHint()
            }
        }
    }

    /// The service's running helper can miss that SwitchyWatcher was just given permission. Starting it again picks it up.
    private func checkWatcher() {
        guard !restartedForAccess, Date().timeIntervalSince(lastWatcherCheck) > 3 else { return }
        lastWatcherCheck = Date()
        Task {
            let trusted = await Task.detached { SetupPaths.watcherAccessibilityTrusted() }.value
            guard trusted == true, client.snapshot?.health.accessibility != true, !restartedForAccess else { return }
            restartedForAccess = true
            SetupPaths.restartDaemon()
        }
    }

    /// The extension picks the tab and its window. macOS lets only the app in use raise another one, so the browser is raised here.
    func bringToFront(_ row: PopoverState.DetectedRow) {
        guard let tabId = row.tabId else { return }
        client.send(command: "focusTab", tabId: tabId)
        let name = client.snapshot?.settings.browserApp
        let browser = NSWorkspace.shared.runningApplications.first { $0.localizedName == name && $0.activationPolicy == .regular }
        guard let url = browser?.bundleURL else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: Setup

    private func facts() -> SetupFlow.Facts {
        let health = client.snapshot?.health
        var facts = SetupFlow.Facts()
        if health?.accessibility == true { facts.working.insert(.access) }
        if CalendarSync.shared.authorized { facts.working.insert(.calendar) }
        if health?.extensionConnected == true { facts.working.insert(.browser) }
        if health?.plugin == true { facts.working.insert(.deck) }
        facts.calendarDenied = CalendarSync.shared.denied
        facts.streamDeckInstalled = SetupPaths.streamDeckApp != nil
        return facts
    }

    /// What worked when setup was last finished, or has worked since. Losing a permission in it brings setup back.
    private var finishedWith: [String]? {
        get { UserDefaults.standard.stringArray(forKey: "setupFinishedWith") }
        set { UserDefaults.standard.set(newValue, forKey: "setupFinishedWith") }
    }

    /// Steps left out of a finished setup that have not worked since. The main screen does not ask for them.
    var skipped: Set<SetupItem> {
        guard let finishedWith else { return [] }
        return Set(SetupItem.allCases).subtracting(finishedWith.compactMap(SetupItem.init))
    }

    private func rememberWhatWorks() {
        guard let before = finishedWith else { return }
        let added = facts().working.map(\.rawValue).filter { !before.contains($0) }
        if !added.isEmpty { finishedWith = before + added }
    }

    func finishSetup() {
        finishedWith = facts().working.map(\.rawValue)
        closeSetup()
        window?.close()
    }

    func presentLaunchWindow() {
        start()
        // Give the background service a moment to answer before deciding what to show.
        launchDecisionPending = true
        refresh()
    }

    private func showLaunchWindow() {
        let facts = facts()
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
        closeSetup()
        wizard = SetupWizard(model: self, flow: flow)
        show(.setup)
        refresh()
    }

    private func closeSetup() {
        wizard?.close()
        wizard = nil
    }

    // MARK: Window

    /// Opens the window under the menu bar icon. SwiftUI has no call for that, so this presses the icon.
    private func openPopover() {
        let windows = NSApp.windows
        // Pressing the icon again would close it.
        if windows.contains(where: { $0.isVisible && $0.className.contains("MenuBarExtra") }) { return }
        if let icon = windows.lazy.compactMap({ Self.statusButton(in: $0.contentView) }).first {
            icon.performClick(nil)
        } else {
            show(.main)
        }
    }

    private static func statusButton(in view: NSView?) -> NSStatusBarButton? {
        guard let view else { return nil }
        return view as? NSStatusBarButton ?? view.subviews.lazy.compactMap { statusButton(in: $0) }.first
    }

    private func show(_ content: Content) {
        let isNew = window == nil
        let window = self.window ?? makeWindow()
        self.window = window
        if let wizard, content == .setup {
            window.title = "Set up Switchy"
            host(SetupView(wizard: wizard), in: window)
        } else {
            closeSetup()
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
        let delegate = SetupWindowDelegate { [weak self] in self?.closeSetup() }
        windowDelegate = delegate
        window.delegate = delegate
        windowResized = NotificationCenter.default.publisher(for: NSWindow.didResizeNotification, object: window)
            .sink { [weak window] _ in
                Task { @MainActor in
                    guard let window, let screen = window.screen else { return }
                    let origin = Self.origin(of: window.frame, keptIn: screen.visibleFrame)
                    if origin != window.frame.origin { window.setFrameOrigin(origin) }
                }
            }
        return window
    }

    /// A window grows downwards. This lifts it when its bottom would leave the screen.
    static func origin(of frame: NSRect, keptIn visible: NSRect) -> NSPoint {
        let highest = visible.maxY - frame.height
        return NSPoint(x: frame.minX, y: max(frame.minY, min(visible.minY, highest)))
    }

    private func host(_ view: some View, in window: NSWindow) {
        let hosting = NSHostingController(rootView: view)
        // The views leave room for the title bar themselves, so the window can be exactly their size.
        hosting.safeAreaRegions = []
        hosting.sizingOptions = .preferredContentSize
        window.contentViewController = hosting
        // The window only takes the view's size later, which would leave a new window off center.
        window.setContentSize(hosting.view.fittingSize)
    }
}

/// Closes the setup hint as soon as the setup window goes away, including the red close button.
@MainActor
private final class SetupWindowDelegate: NSObject, NSWindowDelegate {
    private let onClose: () -> Void

    init(onClose: @escaping () -> Void) {
        self.onClose = onClose
    }

    nonisolated func windowWillClose(_ notification: Notification) {
        MainActor.assumeIsolated { onClose() }
    }
}
