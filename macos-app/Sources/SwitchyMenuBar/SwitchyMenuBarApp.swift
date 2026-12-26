import SwiftUI

@main
struct SwitchyMenuBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        MenuBarExtra {
            PopoverView(model: model)
                .onAppear { model.start() }
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarLabel: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if model.client.connected, let snapshot = model.client.snapshot, snapshot.micMuted {
            let system = snapshot.micMode == "system"
            Image(nsImage: MenuBarIcon.muted(system: system))
                .accessibilityLabel(system ? "Switchy, system mic muted" : "Switchy, mic muted")
        } else if let image = MenuBarIcon.image {
            Image(nsImage: image)
                .renderingMode(.template)
                .accessibilityLabel("Switchy")
        } else {
            Image(systemName: "switch.2")
        }
    }
}

@MainActor
enum MenuBarIcon {
    /// A colored slashed mic to the left of the mark. MenuBarExtra shows only one image, so both are
    /// drawn into it. The mark follows the menu bar's own light or dark look each time it is drawn.
    static func muted(system: Bool) -> NSImage {
        let color = system
            ? NSColor(srgbRed: 1, green: 0.698, blue: 0.141, alpha: 1)
            : NSColor(srgbRed: 0.941, green: 0.529, blue: 0.545, alpha: 1)
        let mic = Art.glyph(.micOff, size: 16)
        let mark = image
        let result = NSImage(size: NSSize(width: 37, height: 18), flipped: false) { _ in
            draw(mic, in: NSRect(x: 0, y: 1, width: 16, height: 16), color: color)
            if let mark { draw(mark, in: NSRect(x: 19, y: 0, width: 18, height: 18), color: .labelColor) }
            return true
        }
        result.cacheMode = .never
        return result
    }

    private nonisolated static func draw(_ image: NSImage, in rect: NSRect, color: NSColor) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.beginTransparencyLayer(in: rect, auxiliaryInfo: nil)
        image.draw(in: rect)
        color.set()
        rect.fill(using: .sourceAtop)
        context.endTransparencyLayer()
    }

    static var image: NSImage? {
        let image = NSImage(named: "MenuBarTemplate")
            ?? Bundle.main.url(forResource: "MenuBarTemplate", withExtension: "png").flatMap { NSImage(contentsOf: $0) }
        image?.isTemplate = true
        image?.size = NSSize(width: 18, height: 18)
        return image
    }
}
