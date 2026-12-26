import SwiftUI

/// The popover's content in a window of its own, for opening Switchy from Finder or Spotlight.
struct MainWindowView: View {
    @ObservedObject var model: AppModel

    /// Room for the window buttons. The title bar is see-through and has no text.
    static let titleBarHeight: CGFloat = 28

    var body: some View {
        PopoverView(model: model, inWindow: true)
            .padding(.top, Self.titleBarHeight)
            .background(GlassBackground())
            .preferredColorScheme(.dark)
    }
}
