import SwiftUI

/// The picture at the top of a setup step. It is gray until the step works.
struct SetupArt: View {
    var step: SetupFlow.Step
    var lit: Bool

    private let secondary = Palette.label(0.7)

    var body: some View {
        switch step {
        case .item(.access): access.modifier(Lit(on: lit))
        case .item(.calendar): calendar.modifier(Lit(on: lit))
        case .item(.browser): browser.modifier(Lit(on: lit))
        case .item(.deck): deck
        default: Image(nsImage: Art.largeMark(off: step == .down, size: 92))
        }
    }

    private struct Lit: ViewModifier {
        var on: Bool
        func body(content: Content) -> some View { content.grayscale(on ? 0 : 1).opacity(on ? 1 : 0.72) }
    }

    private func key(_ art: KeyPreview.Art, _ size: CGFloat) -> some View {
        KeyPreview(art: art, size: size, outlined: false)
    }

    private static let join = KeyPreview.Art(title: "Join", glyph: .calendar, ink: Palette.blue)

    private var access: some View {
        VStack(spacing: 20) {
            HStack(spacing: 12) {
                key(.init(title: "Leave", glyph: .phone, disc: Palette.leave, turn: 135), 104)
                key(.init(title: "Muted", glyph: .micOff, ink: Palette.off, disc: Color(hex: 0x4A2528)), 104)
                key(.init(title: "Camera", glyph: .camera), 104)
            }
            HStack(spacing: 8) {
                ForEach([CallApp.facetime, .zoom, .teams, .slack, .discord, .telegram, .whatsapp]) { CallAppIcon(app: $0, size: 26) }
            }
        }
    }

    private var calendar: some View {
        HStack(spacing: 18) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 2).fill(Palette.blue).frame(width: 4)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Design review").font(.system(size: 14, weight: .semibold)).frame(height: 19)
                    Text("2:30 to 3:00 PM").foregroundStyle(secondary).frame(height: 18)
                    Text("Starts in 8 min").foregroundStyle(secondary).frame(height: 18)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(width: 214, height: 83)
            .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            GlyphView(glyph: .chevronRight, size: 20).foregroundStyle(Color(hex: 0x8E8E96))
            key(Self.join, 104)
        }
    }

    private var browser: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                HStack(spacing: 7) {
                    CallAppIcon(app: .meet, size: 18)
                    Text("Weekly sync").font(.system(size: 12)).fixedSize()
                }
                .frame(width: 118, height: 32)
                .background(Color(hex: 0x3B3B41), in: UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8))
                CallAppIcon(app: .zoom, size: 18).padding(.horizontal, 10)
                CallAppIcon(app: .teams, size: 18).padding(.horizontal, 10)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            HStack(spacing: 10) {
                Text("meet.google.com")
                    .font(.system(size: 12))
                    .foregroundStyle(secondary)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 28)
                    .background(Color(hex: 0x29292D), in: Capsule())
                Image(nsImage: Art.mark(off: !lit, size: 30))
            }
            .padding(.horizontal, 10)
            .frame(height: 48)
            .background(Color(hex: 0x3B3B41))
            Color(hex: 0x1B1B1E).frame(height: 58)
        }
        .frame(width: 380)
        .background(Color(hex: 0x2B2B30))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var deck: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                key(Self.join, 88)
                key(.init(title: "Mic", glyph: .mic), 88)
                key(.init(title: "Camera", glyph: .camera, dimmed: true), 88)
            }
            .modifier(Lit(on: lit))
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.black).frame(width: 284, height: 26)
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 14)
        .background(Color(hex: 0x1B1B1F), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.08)) }
    }
}
