import AppKit
import Combine
import SwiftUI

/// Shows the call start banner in the top right corner and takes it away again.
@MainActor
final class CallBanner {
    /// The service mutes or turns the camera off 1.2 seconds into a call. Waiting shows how the call really starts.
    private static let settle: TimeInterval = 1.5
    private static let stay: TimeInterval = 6
    private static let inset = NSSize(width: 14, height: 12)

    private let client: BridgeClient
    private let openSwitchy: () -> Void
    private var calls = CallStart()
    private var answered = false
    private var watching: Set<AnyCancellable> = []
    private var next: DispatchWorkItem?
    private var panel: NSPanel?
    private var model: CallBannerModel?

    init(client: BridgeClient, openSwitchy: @escaping () -> Void) {
        self.client = client
        self.openSwitchy = openSwitchy
    }

    func start() {
        client.$snapshot.compactMap { $0 }.sink { [weak self] in self?.update($0) }.store(in: &watching)
        client.$connected.removeDuplicates().sink { [weak self] in if !$0 { self?.dismiss() } }.store(in: &watching)
    }

    private func update(_ snapshot: Snapshot) {
        let change = calls.update(snapshot, now: Date())
        if case .started(let answered) = change {
            dismiss()
            self.answered = answered
            after(Self.settle) { [weak self] in self?.show() }
        } else if let state = CallBannerState(snapshot, answered: answered), snapshot.settings.callStartBanner {
            if model?.state != state { model?.state = state }
        } else {
            // The call ended, another one rings, a key test began, or the banner was switched off.
            dismiss()
        }
    }

    private func after(_ delay: TimeInterval, _ action: @escaping () -> Void) {
        next?.cancel()
        let work = DispatchWorkItem(block: action)
        next = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func leaveLater() {
        after(Self.stay) { [weak self] in self?.dismiss() }
    }

    // MARK: Panel

    private func show() {
        guard let snapshot = client.snapshot, snapshot.settings.callStartBanner,
              let state = CallBannerState(snapshot, answered: answered),
              let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let model = CallBannerModel(state: state)
        model.toggleMic = { [weak self] in self?.client.send(command: "toggleMic") }
        model.toggleCamera = { [weak self] in self?.client.send(command: "toggleCamera") }
        model.close = { [weak self] in self?.dismiss() }
        model.openSwitchy = { [weak self] in
            self?.dismiss()
            self?.openSwitchy()
        }
        let host = BannerHost(rootView: CallBannerView(model: model))
        host.onPoint = { [weak self, weak model] pointedAt in
            guard let self, let model, model === self.model else { return }
            model.pointedAt = pointedAt
            if pointedAt { self.next?.cancel() } else { self.leaveLater() }
        }
        let size = host.fittingSize
        let area = screen.visibleFrame
        let frame = NSRect(
            x: area.maxX - Self.inset.width + CallBannerView.margin - size.width,
            y: area.maxY - Self.inset.height + CallBannerView.margin - size.height,
            width: size.width, height: size.height
        )
        let panel = makePanel(frame)
        panel.contentView = host
        self.panel = panel
        self.model = model

        let slides = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.alphaValue = 0
        if slides { panel.setFrame(frame.offsetBy(dx: 60, dy: 0), display: true) }
        panel.orderFrontRegardless()
        animate {
            panel.animator().alphaValue = 1
            if slides { panel.animator().setFrame(frame, display: true) }
        }
        leaveLater()
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: state.spoken, .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }

    private func dismiss() {
        next?.cancel()
        next = nil
        guard let panel else { return }
        self.panel = nil
        model = nil
        panel.ignoresMouseEvents = true
        animate({
            panel.animator().alphaValue = 0
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                panel.animator().setFrame(panel.frame.offsetBy(dx: 60, dy: 0), display: true)
            }
        }, then: { panel.close() })
    }

    private func animate(_ changes: () -> Void, then finish: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.36
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 1, 0.4, 1)
            changes()
        }, completionHandler: finish)
    }

    /// Never becomes the active window, so typing in the call goes on.
    private func makePanel(_ frame: NSRect) -> NSPanel {
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.title = "Call start"
        return panel
    }
}

/// Takes clicks and notices the pointer while another app is active.
private final class BannerHost: NSHostingView<CallBannerView> {
    var onPoint: (Bool) -> Void = { _ in }
    private var pointer: NSTrackingArea?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let pointer { removeTrackingArea(pointer) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        pointer = area
    }

    override func mouseEntered(with event: NSEvent) {
        if event.trackingArea === pointer { onPoint(true) } else { super.mouseEntered(with: event) }
    }

    override func mouseExited(with event: NSEvent) {
        if event.trackingArea === pointer { onPoint(false) } else { super.mouseExited(with: event) }
    }
}
