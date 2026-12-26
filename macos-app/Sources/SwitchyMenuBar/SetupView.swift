import AppKit
import SwiftUI

struct SetupView: View {
    @ObservedObject var model: AppModel
    @State private var copiedMessage: String?
    @State private var extensionMessage: String?
    @State private var copiedDia = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if !model.setup.daemon {
                    daemonBanner
                }
                setupRow(
                    title: "Accessibility",
                    ready: model.setup.accessibilityReady,
                    readyLabel: "Granted",
                    missingLabel: "Needs approval",
                    explanation: "SwitchyWatcher needs Accessibility so Switchy can see desktop call controls and Notification Center banners, then press Answer, Mute, Camera, and Leave. Switchy.app is checked too, so both helpers can be approved from here."
                ) {
                    statusChip("Switchy.app", ok: model.setup.appAccessibility)
                    statusChip("SwitchyWatcher", ok: model.setup.watcherAccessibility)
                    HStack(spacing: 8) {
                        actionButton("Request approval") {
                            _ = SetupPaths.appAccessibilityTrusted(prompt: true)
                            SetupPaths.promptWatcherAccessibility()
                            model.refreshSetup()
                        }
                        actionButton("Open Accessibility") {
                            SetupPaths.openSystemSettings("Privacy_Accessibility")
                        }
                        actionButton("Reveal SwitchyWatcher") {
                            SetupPaths.reveal(SetupPaths.watcherURL)
                        }
                    }
                }
                setupRow(
                    title: "Calendar Access",
                    ready: model.setup.calendar,
                    readyLabel: "Granted",
                    missingLabel: "Needs approval",
                    explanation: "Join Meeting looks up your current or upcoming calendar event to find the call link. Allow Calendar access and macOS will show its standard permission prompt for Switchy."
                ) {
                    HStack(spacing: 8) {
                        actionButton("Allow Calendar Access") {
                            if CalendarSync.shared.denied {
                                SetupPaths.openSystemSettings("Privacy_Calendars")
                            } else {
                                CalendarSync.shared.requestAccess { granted in
                                    if !granted && CalendarSync.shared.denied {
                                        SetupPaths.openSystemSettings("Privacy_Calendars")
                                    }
                                    model.refreshSetup()
                                }
                            }
                        }
                        actionButton("Open Calendar Privacy") {
                            SetupPaths.openSystemSettings("Privacy_Calendars")
                        }
                    }
                }
                setupRow(
                    title: "Browser extension",
                    ready: model.setup.extensionConnected,
                    readyLabel: "Connected",
                    missingLabel: "Needs approval",
                    explanation: "The Dia / Chromium extension tells Switchy about Google Meet, Zoom Web, and Teams Web calls. Load the unpacked extension folder, then keep Dia open so it can connect to the local Switchy service."
                ) {
                    HStack(spacing: 8) {
                        actionButton("Open dia://extensions") {
                            SetupPaths.copy("dia://extensions")
                            if SetupPaths.openDiaExtensions() {
                                extensionMessage = "Opening Dia Extensions. dia://extensions is also copied, so you can paste it in the address bar."
                            } else {
                                NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Dia.app"))
                                extensionMessage = "Copied dia://extensions. Paste it in Dia's address bar."
                            }
                        }
                        actionButton(copiedDia ? "Copied!" : "Copy dia://extensions") {
                            SetupPaths.copy("dia://extensions")
                            copiedDia = true
                            extensionMessage = "Copied dia://extensions"
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copiedDia = false }
                        }
                        actionButton("Reveal extension folder") {
                            if let folder = SetupPaths.extensionFolder() {
                                SetupPaths.reveal(folder)
                                extensionMessage = "Revealed \(folder.path) in Finder"
                            } else {
                                extensionMessage = "Could not find the Switchy extension folder"
                            }
                        }
                    }
                    if let extensionMessage {
                        Text(extensionMessage)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.green)
                            .textSelection(.enabled)
                    }
                }
                setupRow(
                    title: "Stream Deck plugin",
                    ready: model.setup.plugin,
                    readyLabel: "Connected",
                    missingLabel: "Needs approval",
                    explanation: "The Stream Deck plugin sends Mute, Smart Call, and Camera presses to Switchy. Open Stream Deck and add the three Switchy keys if they are missing."
                ) {
                    HStack(spacing: 8) {
                        actionButton("Open Stream Deck") {
                            SetupPaths.openStreamDeck()
                        }
                    }
                }
                footer
            }
            .padding(24)
        }
        .frame(minWidth: 540, idealWidth: 560, minHeight: 640, idealHeight: 720)
        .background(Color(red: 0.11, green: 0.11, blue: 0.12))
        .preferredColorScheme(.dark)
        .onAppear { model.refreshSetup() }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            if let icon = NSImage(contentsOf: Bundle.main.url(forResource: "switchy-icon-1024", withExtension: "png") ?? URL(fileURLWithPath: "")) {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Set up Switchy")
                    .font(.system(size: 22, weight: .semibold))
                Text("Grant the permissions and connect the helpers Switchy needs. This list updates as soon as each step is ready.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private var daemonBanner: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(Color.orange).frame(width: 8, height: 8).padding(.top, 5)
            VStack(alignment: .leading, spacing: 4) {
                Text("Switchy service is not reachable")
                    .font(.system(size: 13, weight: .semibold))
                Text("The local daemon on 127.0.0.1 has to be running before Calendar, the browser extension, and Stream Deck can connect.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            actionButton("Restart service") { SetupPaths.restartDaemon() }
        }
        .padding(12)
        .background(Color.orange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func setupRow<Content: View>(
        title: String,
        ready: Bool,
        readyLabel: String,
        missingLabel: String,
        explanation: String,
        @ViewBuilder actions: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Text(ready ? readyLabel : missingLabel)
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background((ready ? Color.green : Color.orange).opacity(0.18))
                    .foregroundStyle(ready ? Color.green : Color.orange)
                    .clipShape(Capsule())
            }
            Text(explanation)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            actions()
        }
        .padding(14)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func statusChip(_ title: String, ok: Bool) -> some View {
        HStack(spacing: 6) {
            Circle().fill(ok ? Color.green : Color.orange).frame(width: 7, height: 7)
            Text("\(title): \(ok ? "Granted" : "Needs approval")")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    private func actionButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.bordered)
            .controlSize(.small)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let copiedMessage {
                Text(copiedMessage)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.green)
            }
            HStack {
                Text(model.setup.requiredComplete ? "Everything is ready." : "Finish the remaining steps to continue.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Continue") {
                    model.showMain()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!model.setup.requiredComplete)
            }
        }
    }
}
