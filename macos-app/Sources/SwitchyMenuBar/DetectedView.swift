import SwiftUI

/// The call apps and call tabs that are open right now.
struct DetectedView: View {
    var state: PopoverState
    var screenHeight: CGFloat
    var bringToFront: (PopoverState.DetectedRow) -> Void
    var close: () -> Void

    @Environment(\.colorSchemeContrast) private var contrast

    private static let appHeight: CGFloat = 40
    private static let tabHeight: CGFloat = 50
    private var secondary: Color { Palette.label(contrast == .increased ? 1 : 0.7) }

    var body: some View {
        VStack(spacing: 12) {
            header
            if let note = state.detectedNote, state.apps.isEmpty, state.tabs.isEmpty {
                Text(note)
                    .foregroundStyle(secondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 18)
                    .padding(.top, 14)
                    .padding(.bottom, 18)
                    .accessibilityIdentifier("detected-empty")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if !state.apps.isEmpty { section("Desktop apps", state.apps, rowHeight: Self.appHeight) }
                        if !state.tabs.isEmpty { section("Browser tabs", state.tabs, rowHeight: Self.tabHeight) }
                        if let note = state.detectedNote {
                            Text(note).font(.system(size: 12)).foregroundStyle(secondary)
                                .frame(height: 16).padding(.horizontal, 8).padding(.bottom, 4)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.never)
                .frame(height: min(contentHeight, screenHeight - 84))
            }
        }
    }

    /// Every row has a fixed height, so a long list can be capped to the screen without measuring it.
    private var contentHeight: CGFloat {
        var parts: [CGFloat] = []
        if !state.apps.isEmpty { parts.append(26 + Self.appHeight * CGFloat(state.apps.count)) }
        if !state.tabs.isEmpty { parts.append(26 + Self.tabHeight * CGFloat(state.tabs.count)) }
        if state.detectedNote != nil { parts.append(20) }
        return parts.reduce(0, +) + 12 * CGFloat(max(0, parts.count - 1))
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button(action: close) {
                HStack(spacing: 2) {
                    GlyphView(glyph: .chevronLeft, size: 18)
                    Text("Back").fontWeight(.medium)
                }
                .padding(.leading, 6)
                .padding(.trailing, 13)
                .frame(height: 32)
                .background(Color.white.opacity(0.08), in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Back")
            .accessibilityIdentifier("detected-back")
            Text("Detected apps & tabs").font(.system(size: 15, weight: .semibold))
            Spacer(minLength: 0)
        }
        .lineLimit(1)
    }

    private func section(_ title: String, _ rows: [PopoverState.DetectedRow], rowHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 12)).foregroundStyle(secondary)
                .frame(height: 16).padding(.horizontal, 8)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(rows) { item in
                    row(item)
                        .frame(height: rowHeight)
                        .overlay(alignment: .top) {
                            if item.id != rows.first?.id { Rectangle().fill(Palette.label(0.1)).frame(height: 1) }
                        }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 2)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private func row(_ item: PopoverState.DetectedRow) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                CallAppIcon(app: item.app, size: 24)
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.title).frame(height: 17)
                    if let detail = item.detail {
                        Text(detail).font(.system(size: 11)).foregroundStyle(secondary).frame(height: 15)
                    }
                }
                .truncationMode(.tail)
                Spacer(minLength: 0)
                pill(item.status)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("detected-\(item.id)")
            if item.tabId != nil {
                Button { bringToFront(item) } label: { GlyphView(glyph: .toFront, size: 15) }
                    .buttonStyle(FrontStyle())
                    .help("Bring tab to front")
                    .accessibilityLabel("Bring \(item.title) to front")
                    .accessibilityIdentifier(item.id.replacingOccurrences(of: "tab-", with: "tab-front-"))
            }
        }
        .lineLimit(1)
    }

    private func pill(_ status: PopoverState.DetectedStatus) -> some View {
        HStack(spacing: 5) {
            if status != .idle {
                Circle().fill(status == .lobby ? Palette.blue : Palette.good).frame(width: 6, height: 6)
            }
            Text(status.title)
        }
        .font(.system(size: 11))
        .foregroundStyle(status == .idle ? secondary : .white)
        .padding(.horizontal, 8)
        .frame(height: 20)
        .background(Color.white.opacity(0.08), in: Capsule())
        .fixedSize()
    }
}

private struct FrontStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Front(configuration: configuration) }

    private struct Front: View {
        var configuration: Configuration
        @State private var hovered = false

        var body: some View {
            configuration.label
                .foregroundStyle(Palette.label(0.85))
                .frame(width: 28, height: 28)
                .background(Color.white.opacity(hovered ? 0.18 : 0.08), in: Circle())
                .contentShape(Circle())
                .opacity(configuration.isPressed ? 0.7 : 1)
                .onHover { hovered = $0 }
        }
    }
}
