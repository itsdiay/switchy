import SwiftUI

/// One row that says whether Switchy is ready. It opens to the four parts it depends on and what it detects.
struct StatusSection: View {
    var state: PopoverState
    @Binding var isOpen: Bool
    var fix: (SetupItem) -> Void
    var openDetected: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    private var dead: Bool { state.phase == .notRunning }
    private var secondary: Color { Palette.label(contrast == .increased ? 1 : 0.7) }

    var body: some View {
        VStack(spacing: 0) {
            summary
            if isOpen {
                VStack(spacing: 0) {
                    ForEach(state.health) { healthRow($0) }
                    Rectangle()
                        .fill(Palette.label(contrast == .increased ? 0.4 : 0.13))
                        .frame(height: 1)
                        .padding(.vertical, 4)
                }
                .padding(.horizontal, 8)
                detected
            }
        }
    }

    private var summary: some View {
        Button {
            isOpen.toggle()
        } label: {
            HStack(spacing: 10) {
                Circle().fill(dotColor(state.summaryDot)).frame(width: 8, height: 8).frame(width: 18)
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

    private var detected: some View {
        Button(action: openDetected) {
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

    private func healthRow(_ row: PopoverState.HealthRow) -> some View {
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
            Circle().fill(dotColor(row.dot)).frame(width: 8, height: 8).accessibilityHidden(true)
        }
        .lineLimit(1)
        .frame(height: 32)
        .accessibilityElement(children: row.fix == nil ? .combine : .contain)
    }

    private func dotColor(_ dot: PopoverState.Dot) -> Color {
        switch dot {
        case .good: return Palette.good
        case .waiting: return Palette.systemMuted
        case .problem: return Palette.problem
        case .unknown: return Palette.unknown
        }
    }
}

/// A full-width row that lights up under the pointer.
private struct RowStyle: ButtonStyle {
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
