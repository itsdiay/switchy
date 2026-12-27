import AppKit
import SwiftUI

/// Carries out what the setup window asks for, and keeps its flow in step with the Mac.
@MainActor
final class SetupWizard: ObservableObject {
    @Published var flow: SetupFlow

    private unowned let model: AppModel
    private let hint = SettingsHint()
    private var showsHint = false
    private var restartDeadline: Date?

    init(model: AppModel, flow: SetupFlow) {
        self.model = model
        self.flow = flow
    }

    deinit {
        MainActor.assumeIsolated {
            hint.shutDown()
        }
    }

    func refresh(_ facts: SetupFlow.Facts, running: Bool) {
        var next = flow
        if running {
            restartDeadline = nil
            next.update(facts)
        } else {
            next.serviceStopped()
            if let restartDeadline, Date() > restartDeadline {
                self.restartDeadline = nil
                next.phase = .ask
            }
        }
        if let settings = model.client.snapshot?.settings {
            next.lookaheadMinutes = settings.calendarLookaheadMinutes
            next.defaultCallApp = CallApp(rawValue: settings.defaultCallApp) ?? .meet
        }
        if next != flow { flow = next }
        updateHint()
    }

    /// Re-check the hint when the daemon is briefly disconnected and `refresh` is skipped.
    func syncHint() {
        updateHint()
    }

    func primary() {
        let phase = flow.phase
        switch flow.step {
        case .welcome:
            flow.move(1)
        case .done, .review:
            model.finishSetup()
        case .down:
            flow.phase = .waiting
            restartDeadline = Date().addingTimeInterval(15)
            SetupPaths.restartDaemon()
        case .item where phase == .ok:
            flow.move(1)
        case .item(.access):
            if phase == .waiting {
                SetupPaths.openSystemSettings("Privacy_Accessibility")
            } else {
                // macOS adds SwitchyWatcher, the helper that presses the buttons, to the list.
                model.askForAccess()
                flow.phase = .waiting
            }
            showsHint = true
        case .item(.calendar):
            if phase == .denied {
                SetupPaths.openSystemSettings("Privacy_Calendars")
                showsHint = true
            } else {
                flow.phase = .waiting
                model.askForCalendar()
            }
        case .item(.browser):
            // Meetings have to open in the browser that has the extension.
            model.client.send(command: "updateSettings", settings: ["browserApp": flow.browser.appName])
            SetupPaths.openExtensionsPage(in: flow.browser)
            flow.phase = .waiting
        case .item(.deck):
            if phase == .missing {
                SetupPaths.openStreamDeckDownload()
            } else {
                SetupPaths.openStreamDeck()
                flow.phase = .waiting
            }
        }
        updateHint()
    }

    func move(_ by: Int) {
        flow.move(by)
        showsHint = false
        updateHint()
    }

    func fix(_ item: SetupItem) {
        flow.open(item, from: flow.step)
        showsHint = false
        updateHint()
    }

    func close() {
        showsHint = false
        hint.shutDown()
    }

    /// The permission the floating System Settings hint should point at, if setup is still waiting on it.
    nonisolated static func settingsHintItem(flow: SetupFlow, asked: Bool) -> SetupItem? {
        guard asked, let item = flow.item, item.isPermission else { return nil }
        guard flow.phase != .ok, !flow.facts.working.contains(item) else { return nil }
        return item
    }

    private func updateHint() {
        if let item = Self.settingsHintItem(flow: flow, asked: showsHint) {
            hint.follow(for: item)
        } else {
            showsHint = false
            hint.hide()
        }
    }
}

/// A small panel under the System Settings window that points at the switch to turn on.
@MainActor
private final class SettingsHint {
    private static let size = NSSize(width: 400, height: 84)
    private static let settingsBundleIdentifier = "com.apple.systempreferences"
    private var panel: NSPanel?
    private var item: SetupItem = .access
    private var watching = false
    private var activationObserver: NSObjectProtocol?
    private var followTimer: Timer?

    deinit {
        Self.tearDown(panel: panel, timer: followTimer, observer: activationObserver)
    }

    /// Hide the panel and stop following System Settings.
    func hide() {
        watching = false
        followTimer?.invalidate()
        followTimer = nil
        panel?.orderOut(nil)
    }

    /// Tear the panel down so it cannot stay on screen after setup ends.
    func shutDown() {
        hide()
        if let activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(activationObserver)
            self.activationObserver = nil
        }
        panel?.close()
        panel = nil
    }

    func follow(for item: SetupItem) {
        self.item = item
        watching = true
        startWatching()
        reposition()
    }

    private func startWatching() {
        if activationObserver == nil {
            activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.watching else { return }
                    self.reposition()
                }
            }
        }
        if followTimer == nil {
            followTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.watching else { return }
                    self.reposition()
                }
            }
        }
    }

    private func reposition() {
        guard watching, let window = Self.settingsWindow(), let screen = NSScreen.screens.first else {
            panel?.orderOut(nil)
            return
        }
        let panel = self.panel ?? Self.makePanel(for: item)
        self.panel = panel
        if let hosting = panel.contentView as? NSHostingView<SettingsHintView> {
            hosting.rootView = SettingsHintView(item: item)
        }
        // Window positions count from the top of the first screen, AppKit's from its bottom.
        var origin = NSPoint(x: window.midX - Self.size.width / 2, y: screen.frame.maxY - window.maxY - 38)
        let visible = (NSScreen.screens.first { $0.frame.contains(NSPoint(x: window.midX, y: screen.frame.maxY - window.midY)) } ?? screen).visibleFrame
        origin.y = max(origin.y, visible.minY + 8)
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
    }

    /// The System Settings window, only while that app is frontmost.
    private static func settingsWindow() -> CGRect? {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: settingsBundleIdentifier).first,
              app.isActive,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        for window in windows where window[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier {
            guard let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary), frame.height > 200 else { continue }
            return frame
        }
        return nil
    }

    private static func makePanel(for item: SetupItem) -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: SettingsHintView(item: item))
        return panel
    }

    nonisolated private static func tearDown(panel: NSPanel?, timer: Timer?, observer: NSObjectProtocol?) {
        let cleanup = {
            timer?.invalidate()
            if let observer {
                NSWorkspace.shared.notificationCenter.removeObserver(observer)
            }
            panel?.orderOut(nil)
            panel?.close()
        }
        if Thread.isMainThread { cleanup() } else { DispatchQueue.main.async(execute: cleanup) }
    }
}

struct SettingsHintView: View {
    var item: SetupItem = .access

    var body: some View {
        HStack(spacing: 14) {
            Image(nsImage: Art.mark(off: true, size: 40)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.settingsHintTitle).font(.system(size: 14, weight: .semibold))
                Text("This closes by itself when it’s on.").foregroundStyle(Palette.label(0.7))
            }
            Spacer(minLength: 0)
            GlyphView(glyph: .arrowUp, size: 22).foregroundStyle(Palette.blue)
        }
        .font(.system(size: 13))
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .frame(width: 400, height: 84)
        .background(GlassBackground())
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.28), lineWidth: 0.5) }
        .preferredColorScheme(.dark)
    }
}

private extension SetupItem {
    var settingsHintTitle: String {
        switch self {
        case .calendar: return "Turn on Calendar above"
        case .access, .browser, .deck: return "Turn on SwitchyWatcher above"
        }
    }
}
