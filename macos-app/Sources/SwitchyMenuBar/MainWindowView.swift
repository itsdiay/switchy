import SwiftUI

struct MainWindowView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Switchy")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Button("Setup Checklist") {
                    model.showSetup()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 4)
            if !model.setup.requiredComplete {
                Button {
                    model.showSetup()
                } label: {
                    HStack {
                        Circle().fill(Color.orange).frame(width: 7, height: 7)
                        Text("Some setup steps still need approval")
                            .font(.system(size: 12, weight: .medium))
                        Spacer()
                        Text("Open")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .padding(10)
                    .background(Color.orange.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
            PopoverView(model: model, fillsWindow: true)
        }
        .frame(minWidth: 360, idealWidth: 380, minHeight: 620, idealHeight: 700)
        .background(Color(red: 0.11, green: 0.11, blue: 0.12))
        .preferredColorScheme(.dark)
    }
}
