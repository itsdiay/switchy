import SwiftUI
import AppKit

@MainActor
final class SwitchyAppDelegate: NSObject, NSApplicationDelegate {
    let client = BridgeClient()

    func applicationDidFinishLaunching(_ notification: Notification) {
        client.start()
        if let icon = DesignResources.image("switchy-icon-1024.png") {
            NSApp.applicationIconImage = icon
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        client.closeSettings()
    }
}

@main
struct SwitchyMenuBarApp: App {
    @NSApplicationDelegateAdaptor(SwitchyAppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            PopoverView(client: delegate.client)
                .onAppear { delegate.client.start() }
        } label: {
            MenuBarLabel(client: delegate.client)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarLabel: View {
    @ObservedObject var client: BridgeClient

    var body: some View {
        let mute = muteState
        Image(nsImage: MenuBarImages.image(for: mute))
            .accessibilityLabel(accessibilityName(mute))
            .onAppear { client.start() }
    }

    private var muteState: MenuBarImages.State {
        guard client.isOnline, let snapshot = client.snapshot else { return .normal }
        switch snapshot.keys.mic {
        case "muted": return .callMuted
        case "system-muted": return .systemMuted
        default: return .normal
        }
    }

    private func accessibilityName(_ state: MenuBarImages.State) -> String {
        switch state {
        case .normal: return "Switchy"
        case .callMuted: return "Switchy, mic muted"
        case .systemMuted: return "Switchy, system mic muted"
        }
    }
}

@MainActor
private enum MenuBarImages {
    enum State {
        case normal, callMuted, systemMuted
    }

    private static let template = DesignResources.menuBarTemplate()
    private static let call = combined(color: NSColor(srgbRed: 240 / 255, green: 135 / 255, blue: 139 / 255, alpha: 1))
    private static let system = combined(color: NSColor(srgbRed: 1, green: 178 / 255, blue: 36 / 255, alpha: 1))

    static func image(for state: State) -> NSImage {
        switch state {
        case .normal: return template
        case .callMuted: return call
        case .systemMuted: return system
        }
    }

    private static func combined(color: NSColor) -> NSImage {
        let mic = DesignResources.image("micOff.png")
        let mark = template
        // The design places 17 points between the microphone and the mark.
        let size = NSSize(width: 17 + 17 + 18, height: 22)
        let image = NSImage(size: size, flipped: false) { _ in
            if let mic {
                drawTinted(mic, color: color, in: NSRect(x: 0, y: 2.5, width: 17, height: 17))
            }
            drawTinted(mark, color: .labelColor, in: NSRect(x: 34, y: 2, width: 18, height: 18))
            return true
        }
        image.isTemplate = false
        return image
    }

    private static func drawTinted(_ source: NSImage, color: NSColor, in rect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        source.draw(in: rect)
        color.setFill()
        rect.fill(using: .sourceIn)
        context.endTransparencyLayer()
        context.restoreGState()
    }
}
