import SwiftUI

@main
struct SwitchyMenuBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        MenuBarExtra {
            PopoverView(model: model)
                .frame(width: 340, height: 560)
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
        HStack(spacing: 3) {
            if model.client.snapshot?.status == "in-call", model.client.snapshot?.micMuted == true {
                Image(systemName: "mic.slash.fill")
                    .foregroundStyle(model.client.snapshot?.micMode == "system" ? Color.orange : Color.red)
            }
            if let image = MenuBarIcon.image {
                Image(nsImage: image)
                    .renderingMode(.template)
            } else {
                Image(systemName: "switch.2")
            }
        }
    }
}

enum MenuBarIcon {
    static var image: NSImage? {
        let image = NSImage(named: "MenuBarTemplate")
            ?? Bundle.main.url(forResource: "MenuBarTemplate", withExtension: "png").flatMap { NSImage(contentsOf: $0) }
        image?.isTemplate = true
        image?.size = NSSize(width: 18, height: 18)
        return image
    }
}
