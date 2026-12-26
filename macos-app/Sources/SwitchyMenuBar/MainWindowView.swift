import SwiftUI

/// The popover's content in a window of its own, for opening Switchy from Finder or Spotlight.
struct MainWindowView: View {
    @ObservedObject var model: AppModel

    /// Room for the window buttons. The title bar is see-through and has no text.
    static let titleBarHeight: CGFloat = 28

    var body: some View {
        VStack(spacing: 0) {
            if !model.setup.requiredComplete {
                Button {
                    model.showSetup()
                } label: {
                    HStack(spacing: 10) {
                        Circle().fill(Palette.systemMuted).frame(width: 8, height: 8)
                        Text("Some setup steps are left")
                        Spacer(minLength: 0)
                        Text("Open").fontWeight(.semibold)
                    }
                    .font(.system(size: 13))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(Color.white.opacity(0.08), in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(PressStyle())
                .accessibilityIdentifier("open-setup")
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }
            PopoverView(model: model, inWindow: true)
        }
        .padding(.top, Self.titleBarHeight)
        .background(GlassBackground())
        .preferredColorScheme(.dark)
    }
}
