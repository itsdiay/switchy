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
                // macOS adds Switchy to the list and offers to open System Settings.
                _ = SetupPaths.appAccessibilityTrusted(prompt: true)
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
    }

    func move(_ by: Int) {
        flow.move(by)
        showsHint = false
        updateHint()
    }

    func fix(_ item: SetupItem) {
        flow.open(item, from: flow.step)
    }

    func close() {
        showsHint = false
        hint.hide()
    }

    private func updateHint() {
        let item = flow.item
        if item?.isPermission != true || flow.phase == .ok { showsHint = false }
        if showsHint { hint.follow() } else { hint.hide() }
    }
}

/// A small panel under the System Settings window that points at the switch to turn on.
@MainActor
private final class SettingsHint {
    private static let size = NSSize(width: 400, height: 84)
    private var panel: NSPanel?

    func hide() {
        panel?.orderOut(nil)
    }

    func follow() {
        guard let window = Self.settingsWindow(), let screen = NSScreen.screens.first else { return hide() }
        let panel = self.panel ?? Self.makePanel()
        self.panel = panel
        // Window positions count from the top of the first screen, AppKit's from its bottom.
        var origin = NSPoint(x: window.midX - Self.size.width / 2, y: screen.frame.maxY - window.maxY - 38)
        let visible = (NSScreen.screens.first { $0.frame.contains(NSPoint(x: window.midX, y: screen.frame.maxY - window.midY)) } ?? screen).visibleFrame
        origin.y = max(origin.y, visible.minY + 8)
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
    }

    private static func settingsWindow() -> CGRect? {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").first,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        for window in windows where window[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier {
            guard let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary), frame.height > 200 else { continue }
            return frame
        }
        return nil
    }

    private static func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.contentView = NSHostingView(rootView: SettingsHintView())
        return panel
    }
}

struct SettingsHintView: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(nsImage: Art.mark(off: true, size: 40)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Turn on Switchy above").font(.system(size: 14, weight: .semibold))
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
