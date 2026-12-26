import SwiftUI

struct PopoverView: View {
    @ObservedObject var model: AppModel
    var fillsWindow = false

    private var client: BridgeClient { model.client }

    var body: some View {
        // MenuBarExtra proposes an unspecified height. A ScrollView with only
        // maxHeight collapses to a thin bar, so the popover needs a definite size.
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                if !model.setup.requiredComplete {
                    setupBanner
                }
                statusPill
                appBadges
                controls
                healthRow
                Divider().overlay(Color.white.opacity(0.08))
                settings
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: fillsWindow ? nil : 340)
        .frame(
            minWidth: fillsWindow ? 340 : 340,
            idealWidth: fillsWindow ? 380 : 340,
            maxWidth: fillsWindow ? .infinity : 340,
            minHeight: fillsWindow ? 480 : 560,
            idealHeight: fillsWindow ? 560 : 560,
            maxHeight: fillsWindow ? .infinity : 560
        )
        .background(Color(red: 0.11, green: 0.11, blue: 0.12))
        .preferredColorScheme(.dark)
        .onAppear {
            model.start()
            model.refreshSetup()
        }
    }

    private var snapshot: Snapshot? { client.snapshot }

    private var header: some View {
        HStack {
            Text("Switchy")
                .font(.system(size: 15, weight: .semibold))
            Spacer()
            Button("Setup") {
                model.showSetup()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            Text(client.connected ? "Local" : "Offline")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(client.connected ? Color.green : Color.orange)
        }
    }

    private var setupBanner: some View {
        Button {
            model.showSetup()
        } label: {
            HStack {
                Circle().fill(Color.orange).frame(width: 7, height: 7)
                Text("Finish Switchy setup")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text("Open checklist")
                    .font(.system(size: 11, weight: .medium))
            }
            .padding(10)
            .background(Color.orange.opacity(0.14))
            .foregroundStyle(Color.orange)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var statusPill: some View {
        let status = snapshot?.status ?? "idle"
        let label: String = {
            switch status {
            case "incoming":
                return "Incoming · \(snapshot?.appLabel ?? "Call")"
            case "in-call":
                return "In call · \(snapshot?.appLabel ?? "Call") · \(durationText)"
            default:
                return "No active call"
            }
        }()
        return Text(label)
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(pillColor.opacity(0.18))
            .foregroundStyle(pillColor)
            .clipShape(Capsule())
    }

    private var appBadges: some View {
        let sources = snapshot?.settings.sources ?? .allEnabled
        let badges: [(String, Bool)] = [
            ("Meet", sources.meet),
            ("Zoom", sources.zoom),
            ("Slack", sources.slack),
            ("FaceTime", sources.facetime),
            ("Discord", sources.discord),
            ("Telegram", sources.telegram),
            ("WhatsApp", sources.whatsapp),
            ("Teams", sources.teams),
        ]
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 70), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(badges, id: \.0) { name, enabled in
                Text(name)
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity)
                    .background(enabled ? Color.white.opacity(0.12) : Color.white.opacity(0.04))
                    .foregroundStyle(enabled ? Color.white : Color.gray)
                    .clipShape(Capsule())
            }
        }
    }

    private var pillColor: Color {
        switch snapshot?.status {
        case "incoming": return Color.green
        case "in-call": return Color.white
        default: return Color.gray
        }
    }

    private var durationText: String {
        let ms = snapshot?.durationMs ?? 0
        let total = Int(ms / 1000)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private var controls: some View {
        HStack(spacing: 8) {
            controlButton(
                title: micTitle,
                subtitle: micSubtitle,
                color: micColor,
                enabled: true
            ) { client.send(command: "toggleMic") }
            controlButton(
                title: cameraTitle,
                subtitle: "Camera",
                color: cameraColor,
                enabled: snapshot?.cameraAvailable == true
            ) { client.send(command: "toggleCamera") }
            controlButton(
                title: callTitle,
                subtitle: "Call",
                color: callColor,
                enabled: true
            ) { client.send(command: "smartCall") }
        }
    }

    private func controlButton(title: String, subtitle: String, color: Color, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 12, weight: .bold))
                Text(subtitle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(color.opacity(enabled ? 0.18 : 0.08))
            .foregroundStyle(enabled ? color : Color.gray)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private var micTitle: String {
        if snapshot?.micMode == "start" {
            return snapshot?.keys.mic == "muted" ? "START MUTED" : "START UNMUTED"
        }
        switch snapshot?.keys.mic {
        case "muted": return "MUTED"
        case "system-muted": return "SYS MUTED"
        default: return "LIVE"
        }
    }

    private var micSubtitle: String {
        snapshot?.micMode == "start" ? "Next call" : "Mic"
    }

    private var micColor: Color {
        switch snapshot?.keys.mic {
        case "muted": return Color.red
        case "system-muted": return Color.orange
        default: return Color.white
        }
    }

    private var cameraTitle: String {
        switch snapshot?.keys.camera {
        case "off": return "OFF"
        case "on": return "ON"
        default: return "IDLE"
        }
    }

    private var cameraColor: Color {
        snapshot?.keys.camera == "off" ? Color.red : Color.white
    }

    private var callTitle: String {
        switch snapshot?.keys.smartCall {
        case "answer": return "ANSWER"
        case "leave": return "LEAVE"
        default: return "JOIN"
        }
    }

    private var callColor: Color {
        switch snapshot?.keys.smartCall {
        case "answer": return Color.green
        case "leave": return Color.red
        default: return Color.white
        }
    }

    private var healthRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            healthLine("Stream Deck Plugin", ok: snapshot?.health.plugin == true)
            healthLine("Browser Extension", ok: snapshot?.health.extensionConnected == true)
            healthLine("macOS Accessibility", ok: model.setup.accessibilityReady)
            healthLine("Calendar Access", ok: snapshot?.health.calendar == true)
            Button("Open Setup Checklist") {
                model.showSetup()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Color.white.opacity(0.8))
        }
    }

    private func healthLine(_ title: String, ok: Bool) -> some View {
        HStack {
            Circle()
                .fill(ok ? Color.green : Color.orange)
                .frame(width: 7, height: 7)
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer()
            Text(ok ? "Ready" : "Needs setup")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(ok ? Color.green : Color.orange)
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Sources")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            Toggle("Google Meet", isOn: sourceBinding(\.meet))
            Toggle("Zoom", isOn: sourceBinding(\.zoom))
            Toggle("Slack Huddles", isOn: sourceBinding(\.slack))
            Toggle("FaceTime", isOn: sourceBinding(\.facetime))
            Toggle("Discord", isOn: sourceBinding(\.discord))
            Toggle("Telegram", isOn: sourceBinding(\.telegram))
            Toggle("WhatsApp", isOn: sourceBinding(\.whatsapp))
            Toggle("Microsoft Teams", isOn: sourceBinding(\.teams))
            Toggle("Calendar join", isOn: sourceBinding(\.calendar))
            Picker("Default call app", selection: defaultCallAppBinding) {
                ForEach(DefaultCallApp.allCases) { app in
                    Text(app.title).tag(app.rawValue)
                }
            }
            Stepper(
                "Lookahead \(snapshot?.settings.calendarLookaheadMinutes ?? 15) min",
                value: lookaheadBinding,
                in: 1...60
            )
            Button("Setup Checklist") {
                model.showSetup()
            }
            .buttonStyle(.bordered)
            Toggle("Test Key States preview", isOn: previewBinding)
            if snapshot?.settings.previewKeyStates == true {
                Picker("Preview scene", selection: previewSceneBinding) {
                    ForEach(PreviewScene.allCases) { scene in
                        Text(scene.title).tag(scene.rawValue)
                    }
                }
            }
            if let meeting = snapshot?.nextMeeting {
                Text("Next: \(meeting.title)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .toggleStyle(.switch)
        .font(.system(size: 12))
    }

    private func sourceBinding(_ keyPath: WritableKeyPath<SourceToggles, Bool>) -> Binding<Bool> {
        Binding(
            get: { snapshot?.settings.sources[keyPath: keyPath] ?? true },
            set: { value in
                var sources = snapshot?.settings.sources ?? .allEnabled
                sources[keyPath: keyPath] = value
                client.send(command: "updateSettings", settings: [
                    "sources": [
                        "meet": sources.meet,
                        "slack": sources.slack,
                        "facetime": sources.facetime,
                        "zoom": sources.zoom,
                        "discord": sources.discord,
                        "telegram": sources.telegram,
                        "whatsapp": sources.whatsapp,
                        "teams": sources.teams,
                        "systemMic": sources.systemMic,
                        "calendar": sources.calendar,
                    ]
                ])
            }
        )
    }

    private var defaultCallAppBinding: Binding<String> {
        Binding(
            get: { snapshot?.settings.defaultCallApp ?? "meet" },
            set: { value in
                client.send(command: "updateSettings", settings: ["defaultCallApp": value])
            }
        )
    }

    private var lookaheadBinding: Binding<Int> {
        Binding(
            get: { snapshot?.settings.calendarLookaheadMinutes ?? 15 },
            set: { value in
                client.send(command: "updateSettings", settings: ["calendarLookaheadMinutes": value])
            }
        )
    }

    private var previewBinding: Binding<Bool> {
        Binding(
            get: { snapshot?.settings.previewKeyStates ?? false },
            set: { value in
                client.send(command: "updateSettings", settings: ["previewKeyStates": value])
            }
        )
    }

    private var previewSceneBinding: Binding<String> {
        Binding(
            get: { snapshot?.settings.previewScene ?? "idle" },
            set: { value in
                client.send(command: "setPreview", previewScene: value, settings: ["previewKeyStates": true, "previewScene": value])
            }
        )
    }
}

private extension BridgeClient {
    func send(command: String, previewScene: String, settings: [String: Any]) {
        send(command: command, settings: settings, previewScene: previewScene)
    }
}
