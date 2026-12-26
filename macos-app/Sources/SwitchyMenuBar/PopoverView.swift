import SwiftUI
import AppKit

struct PopoverView: View {
    @ObservedObject var client: BridgeClient
    @State private var showingSettings = false
    @State private var mainHeight: CGFloat = 389
    @State private var settingsHeight: CGFloat = 708
    @State private var screenHeight: CGFloat = (NSScreen.main?.visibleFrame.height ?? 800) - 12
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack(alignment: .top) {
            if showingSettings {
                page(isSettings: true) {
                    SettingsView(client: client, onBack: closeSettings)
                }
                .transition(reduceMotion ? .opacity : .move(edge: .trailing))
            } else {
                page(isSettings: false) {
                    MainPopoverView(client: client, onSettings: openSettings)
                }
                .transition(reduceMotion ? .opacity : .move(edge: .leading))
            }
        }
        .frame(width: 340)
        .font(.system(size: 13))
        .foregroundStyle(Color.white)
        .background {
            ZStack {
                HUDMaterial()
                Color(hex: 0x1C1C1F, opacity: contrast == .increased || reduceTransparency ? 1 : 0.78)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(
                    Color.white.opacity(contrast == .increased ? 0.75 : 0.2),
                    lineWidth: contrast == .increased ? 1 : 0.5
                )
                .allowsHitTesting(false)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 22.25)
                .stroke(Color.black.opacity(0.6), lineWidth: 0.5)
                .padding(-0.25)
                .allowsHitTesting(false)
        }
        .background {
            PopoverWindow(onClose: resetPopover, onOpen: preparePopover)
        }
        .preferredColorScheme(.dark)
        .environment(\.colorScheme, .dark)
        .onAppear {
            client.start()
            preparePopover()
        }
        .onDisappear {
            resetPopover()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            updateScreenHeight()
        }
    }

    @ViewBuilder
    private func page<Content: View>(isSettings: Bool, @ViewBuilder content: () -> Content) -> some View {
        let height = isSettings ? settingsHeight : mainHeight
        let inner = content()
            .padding(12)
            .frame(width: 340)
            .fixedSize(horizontal: false, vertical: true)
            .background {
                GeometryReader { geometry in
                    Color.clear
                        .onAppear { record(geometry.size.height, isSettings: isSettings) }
                        .onChange(of: geometry.size.height) { _, newHeight in
                            record(newHeight, isSettings: isSettings)
                        }
                }
            }

        if height > screenHeight {
            ScrollView(.vertical) {
                inner
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(width: 340, height: screenHeight)
        } else {
            inner
        }
    }

    private func record(_ height: CGFloat, isSettings: Bool) {
        guard height > 0 else { return }
        if isSettings {
            if abs(settingsHeight - height) > 0.5 { settingsHeight = height }
        } else {
            if abs(mainHeight - height) > 0.5 { mainHeight = height }
        }
    }

    private func openSettings() {
        client.openSettings()
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            showingSettings = true
        }
    }

    private func closeSettings() {
        client.closeSettings()
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            showingSettings = false
        }
    }

    private func resetPopover() {
        client.closeSettings()
        showingSettings = false
    }

    private func preparePopover() {
        DesignResources.clearAppCache()
        updateScreenHeight()
    }

    private func updateScreenHeight() {
        let screen = NSApp.keyWindow?.screen ?? NSScreen.main ?? NSScreen.screens.first
        screenHeight = max(200, (screen?.visibleFrame.height ?? 800) - 12)
    }
}

private struct ControlTile {
    var id: String
    var label: String
    var state: String
    var glyph: String
    var foreground: Color = .white
    var ink: Color = .white
    var subtitle: Color = Design.secondary
    var background: Color = Design.control
    var disabled = false
    var box: CGFloat = 24
    var dimension: CGFloat = 24
    var disc: Color = .clear
    var rotation: Double = 0
    var app: DefaultCallApp?
    var answerBadge = false
    var command: String
}

private struct MainPopoverView: View {
    @ObservedObject var client: BridgeClient
    let onSettings: () -> Void
    @Environment(\.colorSchemeContrast) private var contrast

    private var online: Bool { client.isOnline }
    private var snapshot: Snapshot? { online ? client.snapshot : nil }

    private var secondary: Color {
        contrast == .increased ? Color.white.opacity(0.92) : Design.secondary
    }

    private var tertiary: Color {
        contrast == .increased ? Color.white.opacity(0.92) : Design.tertiary
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            VStack(spacing: 10) {
                header
                statusPill(now: timeline.date)
                controls(now: timeline.date)
                contextLine
                Rectangle()
                    .fill(Color(hex: 0xEBEBF5, opacity: contrast == .increased ? 0.5 : 0.13))
                    .frame(height: 1)
                    .padding(.horizontal, 8)
                    .accessibilityHidden(true)
                health
            }
        }
    }

    private var header: some View {
        HStack(spacing: 9) {
            SwitchyMark(offline: !online)
            Text("Switchy")
                .font(.system(size: 15, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button(action: onSettings) {
                DesignIcon(name: "settings", size: 18)
                    .frame(width: 32, height: 32)
                    .background(Design.pill, in: Circle())
                    .overlay {
                        Circle().strokeBorder(contrast == .increased ? Color.white.opacity(0.7) : .clear, lineWidth: 1)
                    }
            }
            .buttonStyle(DesignButtonStyle(radius: 16))
            .keyboardShortcut(",", modifiers: .command)
            .accessibilityLabel("Settings")
            .accessibilityIdentifier("open-settings")
            .help("Settings")
        }
        .frame(height: 32)
        .padding(.leading, 8)
    }

    private func appName(_ s: Snapshot) -> String {
        if s.isIPhone { return "iPhone call" }
        return s.callApp?.callTitle ?? s.appLabel
    }

    private func statusPill(now: Date) -> some View {
        let s = snapshot
        let incoming = s?.status == "incoming"
        let active = s?.status == "in-call"
        let title = !online ? "Switchy isn’t running" : incoming ? "Incoming call" : active ? "In call" : "No active call"

        return HStack(spacing: 10) {
            if let s, incoming || active {
                ZStack {
                    if incoming { IncomingPulse() }
                    CallAppIcon(app: s.callApp ?? .meet, size: 24)
                }
                .frame(width: 24, height: 24)
            } else {
                Circle()
                    .fill(online ? Color(hex: 0xEBEBF5, opacity: 0.45) : Design.amber)
                    .frame(width: 8, height: 8)
                    .padding(.leading, 8)
                    .padding(.trailing, 2)
            }
            Text(title)
                .fontWeight(.semibold)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            if let s, incoming || active {
                Text(appName(s))
                    .foregroundStyle(Color(hex: 0xEBEBF5, opacity: contrast == .increased ? 1 : 0.8))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 0)
            if let s, active {
                Text(duration(s, now: now))
                    .monospacedDigit()
                    .foregroundStyle(tertiary)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .frame(maxWidth: .infinity)
        .frame(height: 40)
        .background(Design.pill, in: Capsule())
        .overlay {
            Capsule().strokeBorder(contrast == .increased ? Color.white.opacity(0.7) : .clear, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("call-status")
    }

    private func duration(_ s: Snapshot, now: Date) -> String {
        let milliseconds: Double
        if let started = s.startedAt, started > 0 {
            milliseconds = now.timeIntervalSince1970 * 1000 - started
        } else {
            milliseconds = s.durationMs ?? 0
        }
        let total = max(0, Int(milliseconds / 1000))
        if total >= 3600 {
            return String(format: "%d:%02d:%02d", total / 3600, (total / 60) % 60, total % 60)
        }
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func controls(now: Date) -> some View {
        HStack(spacing: 8) {
            ForEach(tiles(now: now), id: \.id) { tile in
                Button {
                    guard online, !tile.disabled else { return }
                    client.send(command: tile.command)
                } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        tileIcon(tile)
                        Spacer(minLength: 0)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(tile.label)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(tile.ink)
                                .frame(height: 17, alignment: .leading)
                            Text(tile.state)
                                .font(.system(size: 11))
                                .foregroundStyle(contrast == .increased && !tile.disabled ? Color.white : tile.subtitle)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .frame(height: 15, alignment: .leading)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 92)
                    .background(tile.background, in: RoundedRectangle(cornerRadius: 14))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(contrast == .increased ? Color.white.opacity(0.7) : .clear, lineWidth: 1)
                    }
                }
                .buttonStyle(DesignButtonStyle(radius: 14))
                .disabled(tile.disabled)
                .accessibilityLabel(tile.label)
                .accessibilityValue(tile.state)
                .accessibilityIdentifier(tile.id)
            }
        }
    }

    private func tileIcon(_ tile: ControlTile) -> some View {
        ZStack {
            if let app = tile.app {
                CallAppIcon(app: app, size: 30)
            } else {
                Circle().fill(tile.disc)
                DesignIcon(name: tile.glyph, size: tile.dimension, color: tile.foreground)
                    .rotationEffect(.degrees(tile.rotation))
            }
        }
        .frame(width: tile.box, height: tile.box)
        .overlay(alignment: .topLeading) {
            if tile.app != nil {
                ZStack {
                    Circle()
                        .fill(Color(hex: 0x2B3138))
                        .frame(width: 23, height: 23)
                    Circle()
                        .fill(tile.answerBadge ? Design.answer : Design.blue)
                        .frame(width: 18, height: 18)
                    DesignIcon(
                        name: tile.answerBadge ? "phone" : "plus",
                        size: 11,
                        color: tile.answerBadge ? Design.answerInk : Color(hex: 0x04182B)
                    )
                }
                .frame(width: 18, height: 18)
                .offset(x: 21, y: 14)
            }
        }
        .accessibilityHidden(true)
    }

    private func tiles(now: Date) -> [ControlTile] {
        guard let s = snapshot else {
            return [
                ControlTile(id: "control-call", label: "Join", state: "Offline", glyph: "cal", foreground: Design.unknown, ink: Color(hex: 0xA2A2AA), subtitle: Color(hex: 0xA2A2AA), background: .white.opacity(0.04), disabled: true, command: "smartCall"),
                ControlTile(id: "control-mic", label: "Mic", state: "Offline", glyph: "mic", foreground: Design.unknown, ink: Color(hex: 0xA2A2AA), subtitle: Color(hex: 0xA2A2AA), background: .white.opacity(0.04), disabled: true, command: "toggleMic"),
                ControlTile(id: "control-cam", label: "Camera", state: "Offline", glyph: "cam", foreground: Design.unknown, ink: Color(hex: 0xA2A2AA), subtitle: Color(hex: 0xA2A2AA), background: .white.opacity(0.04), disabled: true, command: "toggleCamera"),
            ]
        }

        let active = s.status == "in-call"
        let incoming = s.status == "incoming"
        var call: ControlTile

        switch s.keys.smartCall {
        case "leave":
            let kind: String
            switch s.source {
            case "meet", "zoom", "teams": kind = "meeting"
            case "slack": kind = "huddle"
            default: kind = "call"
            }
            call = ControlTile(id: "control-call", label: "Leave", state: kind, glyph: "phone", box: 34, dimension: 19, disc: Design.leave, rotation: 135, command: "smartCall")
        case "answer":
            let app = s.callApp ?? .meet
            call = ControlTile(id: "control-call", label: "Answer", state: s.isIPhone ? "iPhone call" : app.shortTitle, glyph: "phone", box: 30, app: app, answerBadge: true, command: "smartCall")
        case "start":
            if let app = s.defaultApp {
                call = ControlTile(id: "control-call", label: "Start", state: app.shortTitle, glyph: "", box: 30, app: app, command: "smartCall")
            } else {
                call = ControlTile(id: "control-call", label: "Start", state: "Unavailable", glyph: "phone", foreground: Design.unknown, ink: Color(hex: 0xA2A2AA), subtitle: Color(hex: 0xA2A2AA), background: .white.opacity(0.04), disabled: true, command: "smartCall")
            }
        default:
            var state = ""
            if let meeting = s.nextMeeting {
                let remaining = meeting.startMs / 1000 - now.timeIntervalSince1970
                state = remaining <= 0 ? "now" : "in \(Int(ceil(remaining / 60))) min"
            }
            call = ControlTile(id: "control-call", label: "Join", state: state, glyph: "cal", foreground: Design.blue, command: "smartCall")
        }

        var mic = ControlTile(id: "control-mic", label: "Mic", state: "Unmuted", glyph: "mic", command: "toggleMic")
        if s.keys.mic == "system-muted" {
            mic.state = "System muted"
            mic.glyph = "micOff"
            mic.foreground = Design.amber
            mic.subtitle = Design.amberText
        } else if s.keys.mic == "muted" {
            mic.state = "Muted"
            mic.glyph = "micOff"
            mic.foreground = Design.off
            mic.box = 34
            mic.dimension = 19
            mic.disc = Design.offFill
        }

        var camera = ControlTile(
            id: "control-cam", label: "Camera", state: "Unavailable", glyph: "cam",
            foreground: Design.unknown, ink: Color(hex: 0xA2A2AA), subtitle: Color(hex: 0xA2A2AA),
            background: .white.opacity(0.04), disabled: true, command: "toggleCamera"
        )
        if active && !incoming && !s.isIPhone && s.cameraAvailable {
            camera = ControlTile(id: "control-cam", label: "Camera", state: "On", glyph: "cam", command: "toggleCamera")
            if s.cameraOff || s.keys.camera == "off" {
                camera.state = "Off"
                camera.glyph = "camOff"
                camera.foreground = Design.off
                camera.box = 34
                camera.dimension = 19
                camera.disc = Design.offFill
            }
        }
        return [call, mic, camera]
    }

    private func clean(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }

    private func time(_ milliseconds: Double) -> String {
        Date(timeIntervalSince1970: milliseconds / 1000)
            .formatted(date: .omitted, time: .shortened)
    }

    private var context: (String, String) {
        guard let s = snapshot else { return ("Trying to reconnect", "") }
        if s.status == "incoming" {
            return (clean(s.incoming?.caller) ?? clean(s.callTitle) ?? appName(s), "is calling")
        }
        if s.status == "in-call" {
            let end = s.callEndsAt.map { "until " + time($0) } ?? ""
            return (clean(s.callTitle) ?? appName(s), end)
        }
        if !s.settings.sources.calendar {
            return ("Calendar is off", "")
        }
        if !s.health.calendar {
            return ("Allow Calendar to see your meetings", "")
        }
        if let meeting = s.nextMeeting {
            return (meeting.title, time(meeting.startMs))
        }
        return ("No meeting in the next \(s.settings.calendarLookaheadMinutes) min", "")
    }

    private var contextLine: some View {
        HStack(spacing: 0) {
            Text(context.0)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: context.1.isEmpty ? 0 : 12)
            if !context.1.isEmpty {
                Text(context.1)
                    .monospacedDigit()
                    .foregroundStyle(tertiary)
                    .fixedSize()
            }
        }
        .frame(height: 18)
        .padding(.top, 2)
        .padding(.horizontal, 8)
        .accessibilityElement(children: .combine)
    }

    private var health: some View {
        VStack(spacing: 0) {
            if let s = snapshot {
                healthRow("Stream Deck plugin", icon: "streamdeck", text: s.health.plugin ? "Connected" : "Disconnected", dot: s.health.plugin ? Design.good : Design.problem)

                let tab = browserTab(s)
                healthRow("Browser extension", icon: "browser", text: tab ?? "Waiting for call", dot: tab == nil ? Design.amber : Design.good)

                if !s.settings.sources.calendar {
                    healthRow("Calendar", icon: "calendar-health", text: "Off", dot: Design.unknown)
                } else {
                    healthRow(
                        "Calendar", icon: "calendar-health", text: "Granted",
                        dot: s.health.calendar ? Design.good : Design.problem,
                        fix: s.health.calendar ? nil : "fix-calendar",
                        permission: "Privacy_AllFiles"
                    )
                }
                healthRow(
                    "Accessibility", icon: "accessibility", text: "Granted",
                    dot: s.health.accessibility ? Design.good : Design.problem,
                    fix: s.health.accessibility ? nil : "fix-accessibility",
                    permission: "Privacy_Accessibility"
                )
            } else {
                healthRow("Stream Deck plugin", icon: "streamdeck", text: "Unknown", dot: Design.unknown)
                healthRow("Browser extension", icon: "browser", text: "Unknown", dot: Design.unknown)
                healthRow("Calendar", icon: "calendar-health", text: "Unknown", dot: Design.unknown)
                healthRow("Accessibility", icon: "accessibility", text: "Unknown", dot: Design.unknown)
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 2)
    }

    private func browserTab(_ s: Snapshot) -> String? {
        guard s.status == "in-call", s.callLocation == "web" else { return nil }
        switch s.source {
        case "meet": return "Meet tab"
        case "zoom": return "Zoom tab"
        case "teams": return "Teams tab"
        default: return nil
        }
    }

    private func healthRow(_ name: String, icon: String, text: String, dot: Color, fix: String? = nil, permission: String = "") -> some View {
        HStack(spacing: 10) {
            DesignIcon(
                name: icon, size: 18,
                color: Color(hex: 0xEBEBF5, opacity: contrast == .increased ? 1 : 0.75)
            )
            Text(name)
                .lineLimit(1)
                .fixedSize()
                .frame(maxWidth: .infinity, alignment: .leading)
            if let fix {
                Button {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(permission)") {
                        NSWorkspace.shared.open(url)
                    }
                } label: {
                    Text("Needs permission")
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(Color.white.opacity(0.16), in: Capsule())
                        .overlay {
                            Capsule().strokeBorder(contrast == .increased ? Color.white : .clear, lineWidth: 1)
                        }
                }
                .buttonStyle(DesignButtonStyle(radius: 12))
                .accessibilityLabel("\(name), needs permission")
                .accessibilityHint(permission == "Privacy_AllFiles" ? "Opens Full Disk Access in System Settings" : "Opens Accessibility in System Settings")
                .accessibilityIdentifier(fix)
            } else {
                Text(text)
                    .foregroundStyle(tertiary)
                    .lineLimit(1)
                    .fixedSize()
            }
            Circle()
                .fill(dot)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
        }
        .frame(height: 32)
        .accessibilityElement(children: fix == nil ? .combine : .contain)
    }
}
