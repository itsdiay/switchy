import AppKit
import SwiftUI

struct PopoverSettingsView: View {
    @ObservedObject var client: BridgeClient
    var state: PopoverState
    var screenHeight: CGFloat
    var fix: (SetupItem) -> Void
    /// Only in the main window. The popover follows its design board, which has no such row.
    var openSetup: (() -> Void)?
    var close: () -> Void

    /// The board's height, used until the real one is measured.
    @State private var contentHeight: CGFloat = 716

    private var settings: SettingsState? { client.snapshot?.settings }
    private var sources: SourceToggles { settings?.sources ?? .allEnabled }
    private var defaultApp: CallApp { settings.flatMap { CallApp(rawValue: $0.defaultCallApp) } ?? .meet }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                RoundButton(glyph: .chevronLeft, glyphSize: 20, size: 40, label: "Back", action: close)
                    .accessibilityIdentifier("settings-back")
                Text("Settings").font(.system(size: 15, weight: .semibold))
                Spacer()
            }
            ScrollView {
                VStack(spacing: 12) {
                    StatusSection(state: state, fix: fix)
                    sourceList
                    defaultAppPicker
                    joinWindow
                    callStartBanner
                    keyTests
                    if let openSetup { setupRow(openSetup) }
                }
                .background(GeometryReader { proxy in
                    Color.clear.preference(key: ContentHeight.self, value: proxy.size.height)
                })
            }
            .scrollBounceBehavior(.basedOnSize)
            // Always-visible scroll bars would take width from the rows and cut their text.
            .scrollIndicators(.never)
            .frame(height: min(contentHeight, availableHeight))
            .onPreferenceChange(ContentHeight.self) { height in
                if height > 0 { contentHeight = height }
            }
            .disabled(state.phase == .notRunning)
            .opacity(state.phase == .notRunning ? 0.45 : 1)
        }
    }

    /// Room under the menu bar once the header and padding are taken off.
    private var availableHeight: CGFloat { screenHeight - 92 }

    // MARK: Sources

    private var sourceList: some View {
        VStack(spacing: 0) {
            ForEach(CallApp.allCases) { app in
                sourceRow(app.sourceTitle, note: app.sourceNote, id: "source-\(app.rawValue)", isOn: sourceBinding(app)) {
                    CallAppIcon(app: app, size: 20)
                }
                Rectangle().fill(Palette.label(0.1)).frame(height: 1)
            }
            sourceRow("System mic fallback", note: nil, id: "source-sys", isOn: Binding(
                get: { sources.systemMic },
                set: { on in update { $0.systemMic = on } }
            )) {
                GlyphView(glyph: .mic, size: 18).foregroundStyle(Color(hex: 0xD6D6DC))
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 5)
        .padding(.bottom, 4)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func sourceRow<Icon: View>(
        _ title: String, note: String?, id: String, isOn: Binding<Bool>, @ViewBuilder icon: () -> Icon
    ) -> some View {
        HStack(spacing: 6) {
            HStack(spacing: 10) {
                icon().frame(width: 20, height: 20)
                Text(title).layoutPriority(1)
                if let note {
                    Text(note).font(.system(size: 11)).foregroundStyle(Palette.label(0.66)).minimumScaleFactor(0.9)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(CapsuleSwitchStyle())
                .accessibilityIdentifier(id)
        }
        .lineLimit(1)
        .frame(height: 33)
    }

    private func sourceBinding(_ app: CallApp) -> Binding<Bool> {
        Binding(
            get: { sources[keyPath: app.source] },
            set: { on in
                var next = sources
                next[keyPath: app.source] = on
                var changes: [String: Any] = ["sources": next.payload]
                if let moved = Self.defaultApp(defaultApp, after: next) { changes["defaultCallApp"] = moved.rawValue }
                client.send(command: "updateSettings", settings: changes)
            }
        )
    }

    /// The new default when the current one is switched off, or nil to leave it.
    static func defaultApp(_ current: CallApp, after sources: SourceToggles) -> CallApp? {
        guard !sources[keyPath: current.source] else { return nil }
        return CallApp.allCases.first { sources[keyPath: $0.source] }
    }

    private func update(_ change: (inout SourceToggles) -> Void) {
        var next = sources
        change(&next)
        client.send(command: "updateSettings", settings: ["sources": next.payload])
    }

    // MARK: Default call app

    private var defaultAppPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Default call app")
                Spacer()
                Menu {
                    Picker("Default call app", selection: Binding(
                        get: { defaultApp },
                        set: { client.send(command: "updateSettings", settings: ["defaultCallApp": $0.rawValue]) }
                    )) {
                        ForEach(CallApp.allCases.filter { sources[keyPath: $0.source] }) { app in
                            Label {
                                Text(app.title)
                            } icon: {
                                Image(nsImage: CallAppIcon.menuImage(app))
                            }
                            .tag(app)
                            .accessibilityIdentifier("default-call-app-\(app.rawValue)")
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } label: {
                    HStack(spacing: 7) {
                        CallAppIcon(app: defaultApp, size: 18)
                        Text(defaultApp.title).fontWeight(.medium)
                        GlyphView(glyph: .chevronUpDown, size: 16)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .frame(height: 30)
                    .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .menuStyle(.button)
                .buttonStyle(PressStyle())
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("Default call app")
                .accessibilityValue(defaultApp.title)
                .accessibilityIdentifier("default-call-app")
            }
            .padding(.leading, 8)
            Text("With no call or meeting, Smart Call starts one here.")
                .font(.system(size: 11))
                .foregroundStyle(Palette.label(0.7))
                .frame(height: 15)
                .padding(.horizontal, 8)
        }
    }

    // MARK: Join before a meeting

    private var joinWindow: some View {
        VStack(spacing: 8) {
            switchRow("Show Join before a meeting", id: "source-calendar", isOn: Binding(
                get: { sources.calendar },
                set: { on in update { $0.calendar = on } }
            ))
            SegmentRow(
                items: [5, 10, 15, 30].map { ($0, "\($0) min", "lookahead-\($0)") },
                selected: settings?.calendarLookaheadMinutes,
                radius: 14
            ) { minutes in
                client.send(command: "updateSettings", settings: ["calendarLookaheadMinutes": minutes])
            }
            .padding(3)
            .background(Color.black.opacity(0.28), in: Capsule())
            .opacity(sources.calendar ? 1 : 0.45)
            .disabled(!sources.calendar)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Minutes before a meeting")
        }
    }

    private func switchRow(_ title: String, id: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(CapsuleSwitchStyle())
                .accessibilityIdentifier(id)
        }
        .frame(height: 20)
        .padding(.leading, 8)
        .padding(.trailing, 12)
    }

    // MARK: Call start banner

    private var callStartBanner: some View {
        switchRow("Show a banner when a call starts", id: "call-start-banner", isOn: Binding(
            get: { settings?.callStartBanner ?? true },
            set: { client.send(command: "updateSettings", settings: ["callStartBanner": $0]) }
        ))
    }

    // MARK: Setup

    private func setupRow(_ open: @escaping () -> Void) -> some View {
        HStack {
            Text("Setup")
            Spacer()
            Button(action: open) {
                Text("Check setup")
                    .fontWeight(.medium)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityIdentifier("open-setup")
        }
        .padding(.leading, 8)
    }

    // MARK: Test key states

    private var keyTests: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Test key states").frame(height: 18).padding(.horizontal, 8)
            VStack(spacing: 14) {
                SegmentRow(
                    items: KeyTest.allCases.map { ($0, $0.title, "test-\($0.rawValue)") },
                    selected: KeyTest.showing(state),
                    radius: 11
                ) { test in
                    let current = settings?.previewKeyStates == true ? settings?.previewScene : nil
                    client.send(
                        command: "setPreview",
                        settings: ["previewKeyStates": true],
                        previewScene: test.scene(after: current)
                    )
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Call state to test")
                HStack(spacing: 14) {
                    KeyPreview(art: .call(state))
                    KeyPreview(art: .mic(state))
                    KeyPreview(art: .camera(state))
                }
            }
            .padding([.horizontal, .top], 3)
            .padding(.bottom, 14)
            .background(Color.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

private struct ContentHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// A Stream Deck key as the design draws it: a 144-point picture shown at 84, or larger in setup.
struct KeyPreview: View {
    struct Art {
        var title: String
        var glyph: Glyph?
        var ink: Color = .white
        var disc: Color = .clear
        var turn: Double = 0
        var app: CallApp?
        var badge: Glyph = .plus
        var dimmed = false
        var chip = false

        static func call(_ state: PopoverState) -> Art {
            if state.phase == .notRunning { return Art(title: "Offline", glyph: .phone, dimmed: true) }
            switch state.callTile {
            case .join: return Art(title: "Join", glyph: .calendar, ink: Palette.blue)
            case .start: return Art(title: "Start", app: state.app)
            case .answer: return Art(title: "Answer", app: state.app, badge: .phone)
            case .leave: return Art(title: "Leave", glyph: .phone, disc: Palette.leave, turn: 135)
            }
        }

        static func mic(_ state: PopoverState) -> Art {
            if state.phase == .notRunning { return Art(title: "Offline", glyph: .mic, dimmed: true) }
            switch state.mic {
            case "muted": return Art(title: "Muted", glyph: .micOff, ink: Palette.off, disc: Color(hex: 0x4A2528))
            case "system-muted": return Art(title: "SYS", glyph: .micOff, ink: Palette.systemMuted, chip: true)
            default: return Art(title: "Mic", glyph: .mic)
            }
        }

        static func camera(_ state: PopoverState) -> Art {
            if state.phase == .notRunning { return Art(title: "Offline", glyph: .camera, dimmed: true) }
            switch state.camera {
            case "off": return Art(title: "Off", glyph: .cameraOff, ink: Palette.off, disc: Color(hex: 0x4A2528))
            case "on": return Art(title: "Camera", glyph: .camera)
            default: return Art(title: "Camera", glyph: .camera, dimmed: true)
            }
        }
    }

    var art: Art
    var size: CGFloat = 84
    var outlined = true

    private var scale: CGFloat { size / 144 }
    private var radius: CGFloat { size * 13 / 84 }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Color(hex: art.dimmed ? 0x0E0E10 : 0x1D1D20))
            if let app = art.app {
                CallAppIcon(app: app, size: 68 * scale).position(point(72, 49))
                Circle().fill(Color(hex: 0x1D1D20)).frame(width: 44 * scale).position(point(102, 80))
                Circle()
                    .fill(art.badge == .plus ? Palette.blue : Palette.answer)
                    .frame(width: 38 * scale)
                    .position(point(102, 80))
                GlyphView(glyph: art.badge, size: 22.8 * scale)
                    .foregroundStyle(art.badge == .plus ? Palette.blueInk : Palette.answerInk)
                    .position(point(102, 80))
            } else if let glyph = art.glyph {
                let onDisc = art.disc != .clear
                Circle().fill(art.disc).frame(width: 68 * scale).position(point(72, 56))
                GlyphView(glyph: glyph, size: (onDisc ? 42 : 74.4) * scale)
                    .rotationEffect(.degrees(art.turn))
                    .foregroundStyle(art.dimmed ? Color(hex: 0x66666E) : art.ink)
                    .position(onDisc ? point(72, art.turn == 0 ? 56 : 59) : point(72, 59.2))
            }
            if art.chip {
                RoundedRectangle(cornerRadius: 8 * scale)
                    .fill(Palette.systemMuted)
                    .frame(width: 58 * scale, height: 26 * scale)
                    .position(point(72, 118))
            }
            Text(art.title)
                .font(.system(size: (art.chip ? 19 : 23) * scale, weight: .semibold))
                .foregroundStyle(art.chip ? Color(hex: 0x1C1200) : art.dimmed ? Palette.unknown : .white)
                .position(point(72, 118))
        }
        .frame(width: size, height: size)
        .overlay {
            if outlined {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .inset(by: -0.5)
                    .stroke(Color.white.opacity(0.14), lineWidth: 1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(art.title) key")
        .accessibilityAddTraits(.isImage)
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * scale, y: y * scale) }
}
