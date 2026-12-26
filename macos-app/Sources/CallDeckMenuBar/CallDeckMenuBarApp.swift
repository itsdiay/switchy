import SwiftUI

@main
struct CallDeckMenuBarApp: App {
    @StateObject private var client = BridgeClient()

    var body: some Scene {
        MenuBarExtra {
            PopoverView(client: client)
                .onAppear { client.start() }
        } label: {
            Image(systemName: menuSymbol)
        }
        .menuBarExtraStyle(.window)
    }

    private var menuSymbol: String {
        switch client.snapshot?.status {
        case "incoming": return "phone.arrow.down.left.fill"
        case "in-call":
            return client.snapshot?.micMuted == true ? "mic.slash.fill" : "mic.fill"
        default:
            return "phone.fill"
        }
    }
}
