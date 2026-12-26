import SwiftUI
import AppKit

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

enum Design {
    static let secondary = Color(hex: 0xEBEBF5, opacity: 0.7)
    static let tertiary = Color(hex: 0xEBEBF5, opacity: 0.66)
    static let control = Color.white.opacity(0.09)
    static let pill = Color.white.opacity(0.08)
    static let leave = Color(hex: 0xC8454B)
    static let offFill = Color(hex: 0xF06E73, opacity: 0.24)
    static let off = Color(hex: 0xFF9497)
    static let answer = Color(hex: 0x3FA864)
    static let answerInk = Color(hex: 0x06200F)
    static let blue = Color(hex: 0x4DA8FF)
    static let amber = Color(hex: 0xFFB224)
    static let amberText = Color(hex: 0xFFC75C)
    static let good = Color(hex: 0x30D158)
    static let problem = Color(hex: 0xFF5A5F)
    static let unknown = Color(hex: 0x77777F)
    static let selected = Color(hex: 0xEBEBF5, opacity: 0.26)
}

@MainActor
enum DesignResources {
    private static var cache: [String: NSImage] = [:]
    private static var appCache: [DefaultCallApp: NSImage] = [:]

    static func image(_ name: String, directory: String = "Design") -> NSImage? {
        let key = directory + "/" + name
        if let cached = cache[key] { return cached }
        var roots: [URL] = []
        if let resources = Bundle.main.resourceURL {
            roots.append(resources)
        }
        // Support running the executable directly with `swift run` from macos-app.
        roots.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources"))
        for root in roots {
            let url = root.appendingPathComponent(directory).appendingPathComponent(name)
            if let image = NSImage(contentsOf: url) {
                cache[key] = image
                return image
            }
        }
        return nil
    }

    static func appIcon(_ app: DefaultCallApp) -> NSImage? {
        if let cached = appCache[app] { return cached }
        if app != .meet {
            for identifier in app.bundleIdentifiers {
                if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier),
                   FileManager.default.fileExists(atPath: url.path) {
                    let icon = NSWorkspace.shared.icon(forFile: url.path)
                    appCache[app] = icon
                    return icon
                }
            }
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            let directories = ["/Applications", home + "/Applications", "/System/Applications", "/System/Applications/Utilities"]
            for name in app.applicationNames {
                for directory in directories {
                    let path = directory + "/" + name + ".app"
                    if FileManager.default.fileExists(atPath: path) {
                        let icon = NSWorkspace.shared.icon(forFile: path)
                        appCache[app] = icon
                        return icon
                    }
                }
            }
        }
        return image("app-\(app.rawValue).png")
    }

    static func clearAppCache() {
        appCache.removeAll()
    }

    static func menuBarTemplate() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18))
        for name in ["menu-bar-template.png", "menu-bar-template@2x.png"] {
            if let source = self.image(name),
               let data = source.tiffRepresentation,
               let representation = NSBitmapImageRep(data: data) {
                representation.size = NSSize(width: 18, height: 18)
                image.addRepresentation(representation)
            }
        }
        image.isTemplate = true
        return image
    }
}

struct DesignIcon: View {
    let name: String
    var size: CGFloat = 24
    var color: Color = .white

    var body: some View {
        Group {
            if let image = DesignResources.image(name + ".png") {
                Image(nsImage: image)
                    .renderingMode(.template)
                    .resizable()
                    .interpolation(.high)
                    .foregroundStyle(color)
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct CallAppIcon: View {
    let app: DefaultCallApp
    let size: CGFloat

    var body: some View {
        Group {
            if let image = DesignResources.appIcon(app) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct SwitchyMark: View {
    let offline: Bool

    var body: some View {
        Group {
            if let image = DesignResources.image(offline ? "mark-off.png" : "mark-on.png") {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
            } else {
                Color.clear
            }
        }
        .frame(width: 22, height: 22)
        .accessibilityHidden(true)
    }
}

struct DesignButtonStyle: ButtonStyle {
    var radius: CGFloat = 8

    func makeBody(configuration: Configuration) -> some View {
        DesignButtonBody(configuration: configuration, radius: radius)
    }

    private struct DesignButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let radius: CGFloat
        @Environment(\.isFocused) private var focused

        var body: some View {
            configuration.label
                .contentShape(Rectangle())
                .overlay {
                    RoundedRectangle(cornerRadius: radius)
                        .strokeBorder(focused ? Design.blue : Color.clear, lineWidth: 2)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .opacity(configuration.isPressed ? 0.78 : 1)
        }
    }
}

struct HUDMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        let radius: CGFloat = 22
        let mask = NSImage(size: NSSize(width: radius * 2 + 1, height: radius * 2 + 1), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        mask.resizingMode = .stretch
        view.maskImage = mask
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

struct IncomingPulse: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !reduceMotion {
            TimelineView(.animation) { timeline in
                let phase = timeline.date.timeIntervalSinceReferenceDate
                    .truncatingRemainder(dividingBy: 1.6) / 1.6
                let progress = easeOut(phase)
                RoundedRectangle(cornerRadius: 7 + 0.75)
                    .stroke(Color(hex: 0x5FC987), lineWidth: 1.5)
                    .frame(width: 25.5, height: 25.5)
                    .frame(width: 24, height: 24)
                    .scaleEffect(1 + 0.7 * progress)
                    .opacity(0.7 * (1 - progress))
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    // CSS ease-out is cubic-bezier(0, 0, 0.58, 1).
    private func easeOut(_ x: Double) -> Double {
        var low = 0.0
        var high = 1.0
        for _ in 0..<16 {
            let t = (low + high) / 2
            let bx = 3 * (1 - t) * t * t * 0.58 + t * t * t
            if bx < x { low = t } else { high = t }
        }
        let t = (low + high) / 2
        return 3 * (1 - t) * t * t + t * t * t
    }
}

struct DesignSwitch: View {
    let label: String
    let identifier: String
    let isOn: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) {
                action()
            }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? Color(hex: 0x0A84FF) : Design.selected)
                Capsule()
                    .strokeBorder(contrast == .increased ? Color.white : Color.clear, lineWidth: 1)
                Capsule()
                    .fill(Color.white)
                    .frame(width: 24, height: 16)
                    .shadow(color: .black.opacity(0.3), radius: 1, x: 0, y: 1)
                    .padding(2)
            }
            .frame(width: 42, height: 20)
        }
        .buttonStyle(DesignButtonStyle(radius: 10))
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
        .accessibilityIdentifier(identifier)
    }
}
