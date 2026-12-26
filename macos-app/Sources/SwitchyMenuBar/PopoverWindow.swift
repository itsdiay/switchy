import SwiftUI
import AppKit

struct PopoverWindow: NSViewRepresentable {
    let onClose: () -> Void
    let onOpen: () -> Void

    func makeNSView(context: Context) -> WindowObserverView {
        let view = WindowObserverView()
        view.onClose = onClose
        view.onOpen = onOpen
        return view
    }

    func updateNSView(_ view: WindowObserverView, context: Context) {
        view.onClose = onClose
        view.onOpen = onOpen
    }

    static func dismantleNSView(_ view: WindowObserverView, coordinator: ()) {
        view.detach()
    }
}

final class WindowObserverView: NSView {
    var onClose: (() -> Void)?
    var onOpen: (() -> Void)?
    private weak var observedWindow: NSWindow?
    private var observers: [NSObjectProtocol] = []
    private var visibility: NSKeyValueObservation?
    private var closed = false
    private var timer: Timer?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window !== observedWindow {
            detach()
            if let window { attach(window) }
        }
    }

    private func attach(_ window: NSWindow) {
        observedWindow = window
        closed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: .darkAqua)
        window.hasShadow = true

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.didClose() }
        })
        observers.append(center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkVisibility() }
        })
        observers.append(center.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
            DispatchQueue.main.async { self?.checkVisibility() }
        })
        observers.append(center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkVisibility() }
        })
        // MenuBarExtra can hide its window without closing it or notifying SwiftUI.
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkVisibility() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        visibility = window.observe(\.isVisible, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.checkVisibility() }
        }
    }

    private func checkVisibility() {
        guard let window = observedWindow else { return }
        if !window.isVisible {
            didClose()
        } else if closed {
            closed = false
            onOpen?()
        }
    }

    private func didClose() {
        guard !closed else { return }
        closed = true
        onClose?()
    }

    func detach() {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
        visibility?.invalidate()
        visibility = nil
        timer?.invalidate()
        timer = nil
        observedWindow = nil
    }

    deinit {
        timer?.invalidate()
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }
}
