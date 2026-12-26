import SwiftUI

/// The first card in Settings: one row that says whether Switchy is ready. It opens to the four parts it depends on.
struct StatusSection: View {
    var state: PopoverState
    var fix: (SetupItem) -> Void

    /// What the person chose. Until then it opens only when something needs attention.
    @State private var choice: Bool?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    private var secondary: Color { Palette.label(contrast == .increased ? 1 : 0.7) }

    private var isOpen: Bool { choice ?? (state.attention > 0) }

    var body: some View {
        VStack(spacing: 0) {
            summary
            if isOpen {
                VStack(spacing: 0) {
                    ForEach(state.health) { HealthRowView(row: $0, fix: fix) }
                }
                .padding(.horizontal, 8)
            }
        }
        .padding(4)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("system-status")
    }

    private var summary: some View {
        Button {
            choice = !isOpen
        } label: {
            HStack(spacing: 10) {
                Circle().fill(state.summaryDot.color).frame(width: 8, height: 8).frame(width: 18)
                Text(state.summary).fontWeight(.medium)
                Spacer(minLength: 0)
                GlyphView(glyph: .chevron, size: 16)
                    .foregroundStyle(secondary)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: isOpen)
            }
        }
        .buttonStyle(RowStyle())
        .accessibilityLabel(state.summary)
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
        .accessibilityIdentifier("status-toggle")
    }
}

/// One part Switchy depends on, with a button when a permission is missing.
struct HealthRowView: View {
    var row: PopoverState.HealthRow
    var fix: (SetupItem) -> Void

    @Environment(\.colorSchemeContrast) private var contrast

    private var secondary: Color { Palette.label(contrast == .increased ? 1 : 0.7) }

    var body: some View {
        HStack(spacing: 10) {
            GlyphView(glyph: row.glyph, size: 18).foregroundStyle(Palette.label(0.75))
            Text(row.name)
            Spacer(minLength: 0)
            if let item = row.fix {
                Button {
                    fix(item)
                } label: {
                    Text(row.text)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(Color.white.opacity(0.16), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("\(row.name) needs permission")
                .accessibilityHint("Opens setup")
                .accessibilityIdentifier("fix-\(item == .access ? "accessibility" : item.rawValue)")
            } else {
                Text(row.text).foregroundStyle(secondary)
            }
            Circle().fill(row.dot.color).frame(width: 8, height: 8).accessibilityHidden(true)
        }
        .lineLimit(1)
        .frame(height: 32)
        .accessibilityElement(children: row.fix == nil ? .combine : .contain)
    }
}

extension PopoverState.Dot {
    var color: Color {
        switch self {
        case .good: return Palette.good
        case .waiting: return Palette.systemMuted
        case .problem: return Palette.problem
        case .unknown: return Palette.unknown
        }
    }
}

/// A full-width row that lights up under the pointer.
struct RowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration) }

    private struct Row: View {
        var configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovered = false

        var body: some View {
            configuration.label
                .lineLimit(1)
                .padding(.leading, 8)
                .padding(.trailing, 5)
                .frame(height: 32)
                .background(
                    Color.white.opacity(hovered && isEnabled ? 0.07 : 0),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )
                .contentShape(Rectangle())
                .opacity(configuration.isPressed ? 0.7 : 1)
                .onHover { hovered = $0 }
        }
    }
}
