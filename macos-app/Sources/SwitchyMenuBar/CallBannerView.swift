import SwiftUI

@MainActor
final class CallBannerModel: ObservableObject {
    @Published var state: CallBannerState
    @Published var pointedAt = false
    var toggleMic: () -> Void = {}
    var toggleCamera: () -> Void = {}
    var openSwitchy: () -> Void = {}
    var close: () -> Void = {}

    init(state: CallBannerState) {
        self.state = state
    }
}

/// The One row banner from the design.
struct CallBannerView: View {
    /// Room for the close button, which hangs over the corner.
    static let margin: CGFloat = 8

    @ObservedObject var model: CallBannerModel
    @Environment(\.colorSchemeContrast) private var contrast

    private let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)

    var body: some View {
        HStack(spacing: 11) {
            CallAppIcon(app: model.state.app, size: 34)
            VStack(alignment: .leading, spacing: 0) {
                Text(model.state.title).font(.system(size: 14, weight: .semibold)).frame(height: 18)
                Text(model.state.detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.label(contrast == .increased ? 1 : 0.75))
                    .frame(height: 16)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            HStack(spacing: 6) {
                control("Mic", model.state.micMuted ? .micOff : .mic, off: model.state.micMuted,
                        value: model.state.micMuted ? "Muted" : "On", id: "banner-mic", action: model.toggleMic)
                if let off = model.state.cameraOff {
                    control("Camera", off ? .cameraOff : .camera, off: off,
                            value: off ? "Off" : "On", id: "banner-camera", action: model.toggleCamera)
                }
                Rectangle()
                    .fill(Palette.label(contrast == .increased ? 0.5 : 0.18))
                    .frame(width: 1, height: 22)
                    .padding(.horizontal, 3)
                Button(action: model.openSwitchy) {
                    Image(nsImage: Art.mark(off: false, size: 26))
                        .frame(width: 36, height: 36)
                        .contentShape(Circle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Open Switchy")
                .accessibilityIdentifier("banner-open")
                .help("Open Switchy")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .frame(width: 344)
        .background { GlassBackground().clipShape(shape) }
        .overlay { shape.strokeBorder(Color.white.opacity(contrast == .increased ? 0.6 : 0.2), lineWidth: contrast == .increased ? 1 : 0.5) }
        .overlay(alignment: .topLeading) { closeButton }
        .padding(Self.margin)
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
    }

    private func control(
        _ name: String, _ glyph: Glyph, off: Bool, value: String, id: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            GlyphView(glyph: glyph, size: 19)
                .foregroundStyle(off ? Palette.off : .white)
                .frame(width: 36, height: 36)
                .background(off ? Palette.offDisc : Color.white.opacity(0.12), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(name)
        .accessibilityValue(value)
        .accessibilityIdentifier(id)
        .help("\(name): \(value.lowercased())")
    }

    private var closeButton: some View {
        Button(action: model.close) {
            GlyphView(glyph: .cross, size: 11)
                .frame(width: 22, height: 22)
                .background(Color(hex: 0x4A4B51), in: Circle())
                .overlay { Circle().strokeBorder(Color.black.opacity(0.6), lineWidth: 0.5) }
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Close")
        .accessibilityIdentifier("banner-close")
        .offset(x: -7, y: -7)
        .opacity(model.pointedAt ? 1 : 0)
        .allowsHitTesting(model.pointedAt)
        .animation(.easeOut(duration: 0.15), value: model.pointedAt)
    }
}
