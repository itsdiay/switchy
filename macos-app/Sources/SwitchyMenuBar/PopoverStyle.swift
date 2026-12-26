import AppKit
import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double(hex >> 16 & 0xFF) / 255,
            green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

enum Palette {
    static let leave = Color(hex: 0xC8454B)
    static let off = Color(hex: 0xFF9497)
    static let offDisc = Color(hex: 0xF06E73, opacity: 0.24)
    static let answer = Color(hex: 0x3FA864)
    static let answerInk = Color(hex: 0x06200F)
    static let ring = Color(hex: 0x5FC987)
    static let blue = Color(hex: 0x4DA8FF)
    static let blueInk = Color(hex: 0x04182B)
    static let systemMuted = Color(hex: 0xFFB224)
    static let systemMutedText = Color(hex: 0xFFC75C)
    static let switchOn = Color(hex: 0x0A84FF)
    static let good = Color(hex: 0x30D158)
    static let problem = Color(hex: 0xFF5A5F)
    static let unknown = Color(hex: 0x77777F)
    static let disabledInk = Color(hex: 0xA2A2AA)
    static let selected = label(0.26)

    static func label(_ opacity: Double) -> Color { Color(hex: 0xEBEBF5, opacity: opacity) }
}

struct GlyphView: View {
    var glyph: Glyph
    var size: CGFloat

    var body: some View {
        Image(nsImage: Art.glyph(glyph, size: size))
            .renderingMode(.template)
            .accessibilityHidden(true)
    }
}

/// The installed app's own icon, or the drawn logo when it is not on this Mac.
struct CallAppIcon: View {
    @MainActor static var usesInstalledIcons = true
    @MainActor private static var installed: [CallApp: NSImage] = [:]

    var app: CallApp
    var size: CGFloat

    var body: some View {
        Group {
            if let icon = Self.installedIcon(app) {
                // macOS icons carry a clear margin, so they are drawn larger to fill the same tile.
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: size * 1.22, height: size * 1.22)
            } else {
                Image(nsImage: Art.logo(app, size: size))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    @MainActor static func installedIcon(_ app: CallApp) -> NSImage? {
        guard usesInstalledIcons else { return nil }
        if let icon = installed[app] { return icon }
        for id in app.bundleIdentifiers {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                let icon = NSWorkspace.shared.icon(forFile: url.path)
                installed[app] = icon
                return icon
            }
        }
        return nil
    }

    @MainActor static func menuImage(_ app: CallApp) -> NSImage {
        let icon = installedIcon(app) ?? Art.logo(app, size: 18)
        guard let copy = icon.copy() as? NSImage else { return icon }
        copy.size = NSSize(width: 18, height: 18)
        return copy
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct RoundButton: View {
    var glyph: Glyph
    var glyphSize: CGFloat
    var size: CGFloat
    var label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            GlyphView(glyph: glyph, size: glyphSize)
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(Color.white.opacity(0.08), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
        .help(label)
    }
}

/// The 42 by 20 switch from the design.
struct CapsuleSwitchStyle: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            Capsule()
                .fill(configuration.isOn ? Palette.switchOn : Palette.selected)
                .frame(width: 42, height: 20)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule()
                        .fill(.white)
                        .frame(width: 24, height: 16)
                        .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
                        .padding(2)
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: configuration.isOn)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

/// Equal-width buttons with one highlighted, or none.
struct SegmentRow<Value: Hashable>: View {
    var items: [(value: Value, title: String, id: String)]
    var selected: Value?
    var radius: CGFloat
    var pick: (Value) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.value) { item in
                Button {
                    pick(item.value)
                } label: {
                    Text(item.title)
                        .fontWeight(.medium)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(
                            item.value == selected ? Palette.selected : .clear,
                            in: RoundedRectangle(cornerRadius: radius, style: .continuous)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityAddTraits(item.value == selected ? .isSelected : [])
                .accessibilityIdentifier(item.id)
            }
        }
    }
}

/// Dark glass: the blurred desktop under a cool tint, with a faint warm-to-blue glow along the bottom.
struct GlassBackground: View {
    private let glow: [(color: UInt32, x: CGFloat, opacity: Double)] = [
        (0xFFD24A, 0.24, 0.08), (0xFF5A8C, 0.52, 0.05), (0x4DA8FF, 0.82, 0.08),
    ]

    var body: some View {
        DesktopBlur()
            // Dark enough to keep text readable over a white window.
            .overlay(Color(hex: 0x222428, opacity: 0.72))
            .overlay(alignment: .bottom) {
                GeometryReader { proxy in
                    ForEach(glow, id: \.color) { spot in
                        EllipticalGradient(colors: [Color(hex: spot.color, opacity: spot.opacity), .clear])
                            .frame(width: proxy.size.width * 0.9, height: 170)
                            .position(x: proxy.size.width * spot.x, y: proxy.size.height - 38)
                    }
                }
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct DesktopBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = BlurView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        // The design is dark on every Mac. preferredColorScheme does not reach this AppKit view.
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}

    /// An opaque window hides the desktop from the blur, and menu bar popovers start out opaque.
    private final class BlurView: NSVisualEffectView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.isOpaque = false
            window?.backgroundColor = .clear
        }
    }
}

/// Reports when the window holding this view goes away. `onDisappear` is not sent when a
/// menu bar popover closes, because SwiftUI keeps its view alive.
struct WindowHiddenReader: NSViewRepresentable {
    var onHidden: () -> Void

    func makeNSView(context: Context) -> Reader { Reader() }

    func updateNSView(_ view: Reader, context: Context) { view.onHidden = onHidden }

    final class Reader: NSView {
        var onHidden: () -> Void = {}
        private var wasVisible = false
        private var observer: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
            guard let window else { return }
            wasVisible = window.isVisible
            observer = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.windowChanged() }
            }
        }

        private func windowChanged() {
            // Being covered by another window also changes occlusion, so check that it really closed.
            let visible = window?.isVisible == true
            if wasVisible && !visible { onHidden() }
            wasVisible = visible
        }

        deinit {
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }
    }
}
