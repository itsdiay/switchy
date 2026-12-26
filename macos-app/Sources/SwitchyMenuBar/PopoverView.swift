import SwiftUI

struct PopoverView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var client: BridgeClient
    @State private var page: Page
    /// What the person chose for the status section. Until then it opens only when something needs attention.
    @State private var statusChoice: Bool?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Page { case main, settings, detected }

    private let inWindow: Bool

    init(model: AppModel, inWindow: Bool = false, page: Page = .main, statusOpen: Bool? = nil) {
        self.model = model
        client = model.client
        self.inWindow = inWindow
        _page = State(initialValue: page)
        _statusChoice = State(initialValue: statusOpen)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let state = PopoverState(snapshot: client.snapshot, connected: client.connected, now: model.clock())
            ZStack(alignment: .top) {
                switch page {
                case .settings:
                    PopoverSettingsView(client: client, state: state, screenHeight: model.screenHeight(),
                                        openSetup: inWindow ? { model.showSetup() } : nil) { show(.main) }
                        .transition(slide(from: .trailing))
                case .detected:
                    DetectedView(state: state, screenHeight: model.screenHeight(), bringToFront: model.bringToFront) { show(.main) }
                        .transition(slide(from: .trailing))
                case .main:
                    PopoverMainView(
                        client: client, state: state,
                        statusOpen: Binding(get: { statusChoice ?? (state.attention > 0) }, set: { statusChoice = $0 }),
                        fix: { model.showSetup(for: $0) }, open: show
                    )
                    .transition(slide(from: .leading))
                }
            }
            .onChange(of: state.attention) { before, now in
                // A new problem opens the section even if it was closed by hand.
                if now > before { statusChoice = nil }
            }
        }
        .padding(12)
        .frame(width: 340)
        // MenuBarExtra proposes no height, so the content has to ask for its own.
        .fixedSize(horizontal: false, vertical: true)
        .clipped()
        .font(.system(size: 13))
        .foregroundStyle(.white)
        .background {
            if !inWindow { GlassBackground().ignoresSafeArea() }
        }
        .background(WindowHiddenReader {
            endKeyTest()
            page = .main
            statusChoice = nil
        })
        .preferredColorScheme(.dark)
        .onAppear {
            model.start()
        }
    }

    private func show(_ next: Page) {
        if next != .settings { endKeyTest() }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { page = next }
    }

    private func slide(from edge: Edge) -> AnyTransition {
        reduceMotion ? .identity : .move(edge: edge).combined(with: .opacity)
    }

    /// The daemon ignores real commands while a test scene is on, so it must never outlive Settings.
    private func endKeyTest() {
        guard client.snapshot?.settings.previewKeyStates == true else { return }
        client.send(command: "setPreview", settings: ["previewKeyStates": false])
    }
}

struct PopoverMainView: View {
    var client: BridgeClient
    var state: PopoverState
    @Binding var statusOpen: Bool
    var fix: (SetupItem) -> Void
    var open: (PopoverView.Page) -> Void

    @Environment(\.colorSchemeContrast) private var contrast

    private var dead: Bool { state.phase == .notRunning }
    private var secondary: Color { Palette.label(contrast == .increased ? 1 : 0.7) }

    var body: some View {
        VStack(spacing: 10) {
            header
            statusPill
            HStack(spacing: 8) {
                callTile
                micTile
                cameraTile
            }
            HStack(spacing: 12) {
                Text(state.context).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 0)
                Text(state.contextDetail).monospacedDigit().foregroundStyle(secondary).fixedSize()
            }
            .frame(height: 18)
            .padding(.horizontal, 8)
            .padding(.top, 2)
            .accessibilityElement(children: .combine)
            VStack(spacing: 6) {
                hairline
                VStack(spacing: 0) {
                    detectedRow
                    hairline.padding(.vertical, 4)
                    StatusSection(state: state, isOpen: $statusOpen, fix: fix)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 9) {
            Image(nsImage: Art.mark(off: dead, size: 22)).accessibilityHidden(true)
            Text("Switchy").font(.system(size: 15, weight: .semibold))
            Spacer()
            RoundButton(glyph: .sliders, glyphSize: 18, size: 32, label: "Settings") { open(.settings) }
                .accessibilityIdentifier("open-settings")
        }
        .padding(.leading, 8)
    }

    private var statusPill: some View {
        HStack(spacing: 10) {
            if state.phase == .incoming || state.phase == .inCall {
                CallAppIcon(app: state.app, size: 24)
                    .background { if state.phase == .incoming { IncomingPulse() } }
            } else {
                Circle()
                    .fill(dead ? Palette.systemMuted : Palette.label(0.45))
                    .frame(width: 8, height: 8)
                    .padding(.leading, 8)
                    .padding(.trailing, 2)
            }
            Text(state.status).fontWeight(.semibold)
            Text(state.appName).foregroundStyle(Palette.label(0.8))
            Spacer(minLength: 0)
            Text(state.elapsed).monospacedDigit().foregroundStyle(secondary)
        }
        .lineLimit(1)
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .frame(height: 40)
        .background(Color.white.opacity(0.08), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("call-status")
    }

    private var hairline: some View {
        Rectangle()
            .fill(Palette.label(contrast == .increased ? 0.4 : 0.13))
            .frame(height: 1)
            .padding(.horizontal, 8)
    }

    private var detectedRow: some View {
        Button {
            open(.detected)
        } label: {
            HStack(spacing: 10) {
                GlyphView(glyph: .windows, size: 18).foregroundStyle(Palette.label(0.75))
                Text("Detected apps & tabs").foregroundStyle(dead ? Palette.disabledInk : .white)
                Spacer(minLength: 0)
                Text(state.detectedCount).foregroundStyle(secondary)
                GlyphView(glyph: .chevron, size: 16).foregroundStyle(secondary).padding(.leading, -6)
            }
        }
        .buttonStyle(RowStyle())
        .disabled(dead)
        .accessibilityLabel("Detected apps and tabs")
        .accessibilityValue(state.detectedCount)
        .accessibilityIdentifier("open-detected")
    }

    // MARK: Controls

    private var callTile: some View {
        let title: String
        let icon: AnyView
        switch state.callTile {
        case .join:
            title = "Join"
            icon = AnyView(plainGlyph(.calendar, Palette.blue))
        case .start:
            title = "Start"
            icon = AnyView(appGlyph(badge: .plus, fill: Palette.blue, ink: Palette.blueInk))
        case .answer:
            title = "Answer"
            icon = AnyView(appGlyph(badge: .phone, fill: Palette.answer, ink: Palette.answerInk))
        case .leave:
            title = "Leave"
            icon = AnyView(discGlyph(.phone, disc: Palette.leave, ink: .white, turn: 135))
        }
        return tile("control-call", title, state.callDetail, enabled: !dead, command: "smartCall") { icon }
    }

    private var micTile: some View {
        let muted = state.mic == "muted", system = state.mic == "system-muted"
        let start = state.micMode == "start"
        return tile(
            "control-mic", "Mic",
            dead ? "Offline" : start ? (muted ? "Starts muted" : "Starts unmuted") : muted ? "Muted" : system ? "System muted" : "Unmuted",
            detailColor: system ? Palette.systemMutedText : nil, enabled: !dead, command: "toggleMic"
        ) {
            if muted {
                discGlyph(.micOff, disc: Palette.offDisc, ink: Palette.off)
            } else {
                plainGlyph(system ? .micOff : .mic, system ? Palette.systemMuted : .white)
            }
        }
    }

    private var cameraTile: some View {
        let available = !dead && state.camera != "idle"
        return tile(
            "control-cam", "Camera",
            state.cameraDetail,
            enabled: available, command: "toggleCamera"
        ) {
            if available && state.camera == "off" {
                discGlyph(.cameraOff, disc: Palette.offDisc, ink: Palette.off)
            } else {
                plainGlyph(.camera, available ? .white : Palette.unknown)
            }
        }
    }

    private func tile<Icon: View>(
        _ id: String, _ title: String, _ detail: String, detailColor: Color? = nil,
        enabled: Bool, command: String, @ViewBuilder icon: () -> Icon
    ) -> some View {
        Button {
            client.send(command: command)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                icon()
                Spacer(minLength: 0)
                Text(title).fontWeight(.semibold).frame(height: 17).padding(.bottom, 3)
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(enabled ? detailColor ?? secondary : Palette.disabledInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(height: 15)
            }
            .foregroundStyle(enabled ? .white : Palette.disabledInk)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 92)
            .background(
                Color.white.opacity(enabled ? 0.09 : 0.04),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay {
                if contrast == .increased {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.label(0.5))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .disabled(!enabled)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(title)
        .accessibilityValue(detail)
        .accessibilityIdentifier(id)
    }

    private func plainGlyph(_ glyph: Glyph, _ color: Color) -> some View {
        GlyphView(glyph: glyph, size: 24).foregroundStyle(dead ? Palette.unknown : color)
    }

    private func discGlyph(_ glyph: Glyph, disc: Color, ink: Color, turn: Double = 0) -> some View {
        GlyphView(glyph: glyph, size: 19)
            .rotationEffect(.degrees(turn))
            .foregroundStyle(ink)
            .frame(width: 34, height: 34)
            .background(disc, in: Circle())
    }

    private func appGlyph(badge: Glyph, fill: Color, ink: Color) -> some View {
        CallAppIcon(app: state.app, size: 30)
            .overlay(alignment: .bottomTrailing) {
                GlyphView(glyph: badge, size: 11)
                    .foregroundStyle(ink)
                    .frame(width: 18, height: 18)
                    .background(fill, in: Circle())
                    .background { Circle().fill(Color(hex: 0x2B3138)).padding(-2.5) }
                    .offset(x: 9, y: 2)
            }
    }
}

private struct IncomingPulse: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = false

    var body: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .stroke(Palette.ring, lineWidth: 1.5)
            .padding(-0.75)
            .scaleEffect(grown ? 1.7 : 1)
            .opacity(grown ? 0 : 0.7)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { grown = true }
            }
    }
}
