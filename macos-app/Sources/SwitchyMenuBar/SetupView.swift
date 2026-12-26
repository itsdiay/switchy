import SwiftUI

struct SetupView: View {
    static let size = CGSize(width: 520, height: 560)

    @ObservedObject var wizard: SetupWizard
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var flow: SetupFlow { wizard.flow }
    private var page: SetupFlow.Page { flow.page }
    private var isWizard: Bool { flow.step != .review && flow.step != .down }
    private var isList: Bool { flow.item == nil && flow.step != .down }
    private let secondary = Palette.label(0.7)

    var body: some View {
        VStack(spacing: 0) {
            titleBar
            if flow.step != .review {
                SetupArt(step: flow.step, lit: flow.phase == .ok)
                    .frame(maxWidth: .infinity)
                    .frame(height: isList ? 148 : 216)
                    .background(Color.black.opacity(0.26))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
                    }
                    .padding(.horizontal, 16)
                    .accessibilityHidden(true)
            }
            content
                .padding(.horizontal, 32)
                .padding(.top, 22)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            footer
        }
        .font(.system(size: 13))
        .foregroundStyle(.white)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(GlassBackground())
        .preferredColorScheme(.dark)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: flow.phase == .ok)
    }

    private var titleBar: some View {
        ZStack {
            if isWizard {
                HStack(spacing: 4) {
                    ForEach(SetupItem.allCases) { item in
                        Capsule()
                            .fill(flow.facts.working.contains(item) ? .white : flow.item == item ? Palette.blue : Color.white.opacity(0.2))
                            .frame(height: 4)
                    }
                }
                .frame(width: 164)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(progress)
            } else {
                Text("Switchy setup").fontWeight(.semibold)
            }
        }
        // In line with the window buttons, which macOS places.
        .frame(height: 28)
        .frame(maxWidth: .infinity)
        .frame(height: 44, alignment: .top)
    }

    private var progress: String {
        if let item = flow.item, let index = SetupItem.allCases.firstIndex(of: item) { return "Step \(index + 1) of 4" }
        return flow.step == .done ? "Setup finished" : "Four steps"
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(page.title)
                .font(.system(size: 22, weight: .bold))
                .tracking(-0.2)
                .frame(height: 28)
                .accessibilityAddTraits(.isHeader)
            if !page.text.isEmpty {
                Text(page.text)
                    .font(.system(size: 14))
                    .lineSpacing(3)
                    .foregroundStyle(Palette.label(0.78))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 7)
            }
            if isList { rows.padding(.top, 16) }
            if page.picksBrowser { browserPicker.padding(.top, 18) }
            if !page.steps.isEmpty { steps.padding(.top, 14) }
            if page.dragsExtension { extensionTile.padding(.top, 14) }
            if let status = page.status { statusLine(status).padding(.top, 16) }
        }
    }

    // MARK: List

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(SetupItem.allCases) { item in
                let line: CGFloat = item == .access ? 0 : 1
                // Whole-point heights, so no line falls between pixels and disappears.
                row(item)
                    .frame(height: flow.step == .review ? 62 : flow.step == .done ? 42 : 46)
                    .padding(.top, line)
                    .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.12)).frame(height: line / 2) }
            }
        }
    }

    private func row(_ item: SetupItem) -> some View {
        let working = flow.facts.working.contains(item)
        return HStack(spacing: 12) {
            GlyphView(glyph: item.glyph, size: 20).foregroundStyle(Color(hex: 0xD5D5DA))
            VStack(alignment: .leading, spacing: 0) {
                Text(item.name).fontWeight(.semibold).frame(height: 18)
                if flow.step != .done {
                    Text(item.note).font(.system(size: 12)).foregroundStyle(secondary).frame(height: 16)
                }
            }
            Spacer(minLength: 0)
            if working {
                HStack(spacing: 6) {
                    Circle().fill(Palette.good).frame(width: 8, height: 8)
                    Text(item.isPermission ? "On" : "Connected").font(.system(size: 12)).foregroundStyle(secondary)
                }
            } else if flow.step != .welcome {
                let title = flow.step == .review && item.isPermission ? "Turn on" : "Set up"
                Button(title) { wizard.fix(item) }
                    .buttonStyle(SetupButtonStyle(kind: .small))
                    .accessibilityLabel("\(title) \(item.name)")
                    .accessibilityIdentifier("setup-fix-\(item.rawValue)")
            }
        }
        .accessibilityElement(children: working || flow.step == .welcome ? .combine : .contain)
    }

    // MARK: Browser

    private var browserPicker: some View {
        let installed = SetupBrowser.allCases.filter { $0.installedURL != nil }
        return HStack(spacing: 12) {
            Text("Browser")
            Menu {
                Picker("Browser", selection: $wizard.flow.browser) {
                    ForEach(installed.isEmpty ? SetupBrowser.allCases : installed) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                HStack(spacing: 8) {
                    Text(flow.browser.rawValue)
                    Spacer(minLength: 0)
                    GlyphView(glyph: .chevronDown, size: 14)
                }
                .foregroundStyle(.white)
                .padding(.leading, 12)
                .padding(.trailing, 9)
                .frame(width: 141, height: 30)
                .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(PressStyle())
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Browser")
            .accessibilityValue(flow.browser.rawValue)
            .accessibilityIdentifier("setup-browser")
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(page.steps.enumerated()), id: \.offset) { index, step in
                HStack(spacing: 6) {
                    Text("\(index + 1).").monospacedDigit().frame(width: 16, alignment: .trailing)
                    Text(step)
                }
                .frame(height: 21)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var extensionTile: some View {
        let folder = SetupPaths.extensionFolder()
        return Button {
            if let folder { SetupPaths.reveal(folder) }
        } label: {
            HStack(spacing: 10) {
                GlyphView(glyph: .folder, size: 22).foregroundStyle(Color(hex: 0x7CC0FF))
                Text("Switchy extension").fontWeight(.semibold)
                Spacer(minLength: 0)
                Text("Drag me").font(.system(size: 12)).foregroundStyle(secondary)
                GlyphView(glyph: .grip, size: 18).foregroundStyle(Color(hex: 0xA5A5AD))
            }
            .padding(.horizontal, 12)
            .frame(height: 46)
            .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .onDrag { folder.map { NSItemProvider(object: $0 as NSURL) } ?? NSItemProvider() }
        .accessibilityLabel("Switchy extension folder")
        .accessibilityHint("Drag it onto the Extensions page, or press to show it in Finder")
        .accessibilityIdentifier("setup-drag")
    }

    // MARK: Status and buttons

    private func statusLine(_ status: String) -> some View {
        HStack(spacing: 10) {
            if flow.phase == .ok {
                GlyphView(glyph: .check, size: 12)
                    .foregroundStyle(Palette.answerInk)
                    .frame(width: 20, height: 20)
                    .background(Palette.good, in: Circle())
            } else {
                Spinner()
            }
            Text(status)
            Spacer(minLength: 0)
            if let help = page.help {
                Button(help) { wizard.flow.phase = .stuck }
                    .buttonStyle(SetupButtonStyle(kind: .small))
                    .accessibilityIdentifier("setup-help")
            }
        }
        .frame(height: 28)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if flow.item != nil {
                Button("Back") { wizard.move(-1) }
                    .buttonStyle(SetupButtonStyle(kind: .plain))
                    .accessibilityIdentifier("setup-back")
            }
            Spacer(minLength: 0)
            if let skip = page.skip {
                Button(skip) { wizard.move(1) }
                    .buttonStyle(SetupButtonStyle(kind: .plain))
                    .accessibilityIdentifier("setup-skip")
            }
            if let primary = page.primary {
                Button(primary) { wizard.primary() }
                    .buttonStyle(SetupButtonStyle(kind: .primary))
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("setup-primary")
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 68)
        .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.14)).frame(height: 0.5) }
        .padding(.horizontal, 16)
    }
}

private struct SetupButtonStyle: ButtonStyle {
    enum Kind { case small, plain, primary }
    var kind: Kind

    func makeBody(configuration: Configuration) -> some View {
        let small = kind == .small
        configuration.label
            .font(.system(size: small ? 12 : 13, weight: kind == .primary ? .semibold : .medium))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, small ? 12 : kind == .primary ? 18 : 14)
            .frame(height: small ? 28 : 34)
            .background(
                kind == .primary ? Color(hex: 0x0A6CDB) : .white.opacity(small ? 0.12 : 0.1),
                in: RoundedRectangle(cornerRadius: small ? 8 : 9, style: .continuous)
            )
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private struct Spinner: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turned = false

    var body: some View {
        Circle()
            .stroke(Color.white.opacity(0.22), lineWidth: 2)
            .overlay { Circle().trim(from: 0, to: 0.25).stroke(.white, lineWidth: 2).rotationEffect(.degrees(turned ? 225 : -135)) }
            .padding(1)
            .frame(width: 14, height: 14)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { turned = true }
            }
    }
}
