import SwiftUI

struct PopoverView: View {
    @ObservedObject var client: BridgeClient

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            statusPill
            controls
            healthRow
            Divider().overlay(Color.white.opacity(0.08))
            settings
        }
        .padding(16)
        .frame(width: 340)
        .background(Color(red: 0.11, green: 0.11, blue: 0.12))
        .preferredColorScheme(.dark)
    }

    private var snapshot: Snapshot? { client.snapshot }

    private var header: some View {
        HStack {
            Text("CallDeck")
                .font(.system(size: 15, weight: .semibold))
            Spacer()
            Text(client.connected ? "Local" : "Offline")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(client.connected ? Color.green : Color.orange)
        }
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
                subtitle: "Mic",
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
        switch snapshot?.keys.mic {
        case "muted": return "MUTED"
        case "system-muted": return "SYS MUTED"
        default: return "LIVE"
        }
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
            healthLine("macOS Accessibility", ok: snapshot?.health.accessibility == true)
            healthLine("Calendar Access", ok: snapshot?.health.calendar == true)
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
            Toggle("Slack Huddles", isOn: sourceBinding(\.slack))
            Toggle("FaceTime", isOn: sourceBinding(\.facetime))
            Toggle("System mic fallback", isOn: sourceBinding(\.systemMic))
            Toggle("Calendar join", isOn: sourceBinding(\.calendar))
            Stepper(
                "Lookahead \(snapshot?.settings.calendarLookaheadMinutes ?? 15) min",
                value: lookaheadBinding,
                in: 1...60
            )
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
                var sources = snapshot?.settings.sources ?? SourceToggles(meet: true, slack: true, facetime: true, systemMic: true, calendar: true)
                sources[keyPath: keyPath] = value
                client.send(command: "updateSettings", settings: [
                    "sources": [
                        "meet": sources.meet,
                        "slack": sources.slack,
                        "facetime": sources.facetime,
                        "systemMic": sources.systemMic,
                        "calendar": sources.calendar,
                    ]
                ])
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
