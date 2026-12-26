import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var client: BridgeClient
    let onBack: () -> Void
    @State private var menuOpen = false
    @FocusState private var focusedItem: DefaultCallApp?
    @FocusState private var defaultButtonFocused: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    private var online: Bool { client.isOnline }
    private var snapshot: Snapshot? { online ? client.snapshot : nil }

    private var border: Color {
        contrast == .increased ? Color.white.opacity(0.7) : .clear
    }

    private var secondary: Color {
        contrast == .increased ? Color.white.opacity(0.92) : Design.secondary
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Button(action: onBack) {
                    DesignIcon(name: "back", size: 20)
                        .frame(width: 40, height: 40)
                        .background(Design.pill, in: Circle())
                        .overlay { Circle().strokeBorder(border, lineWidth: 1) }
                }
                .buttonStyle(DesignButtonStyle(radius: 20))
                .accessibilityLabel("Back")
                .accessibilityIdentifier("settings-back")
                .help("Back")

                Text("Settings")
                    .font(.system(size: 15, weight: .semibold))
                    .padding(.leading, 4)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
            .frame(height: 40)

            sources
            defaultCallApp
                .zIndex(5)
            calendar
            testKeys
        }
        .background {
            // Escape closes the menu first, then returns to the main view.
            Button("") {
                if menuOpen { closeMenu() } else { onBack() }
            }
            .keyboardShortcut(.cancelAction)
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
        }
        .background {
            OutsideClickMonitor(enabled: menuOpen) {
                menuOpen = false
            }
        }
        .onChange(of: online) { _, isOnline in
            if !isOnline { menuOpen = false }
        }
    }

    private var sources: some View {
        VStack(spacing: 0) {
            ForEach(Array(DefaultCallApp.allCases.enumerated()), id: \.element) { index, app in
                sourceRow(
                    name: app.sourceTitle,
                    note: app.note,
                    app: app,
                    identifier: "source-\(app.rawValue)",
                    key: app.rawValue,
                    path: app.sourceKey,
                    first: index == 0
                )
            }
            sourceRow(
                name: "System mic fallback",
                note: "",
                app: nil,
                identifier: "source-sys",
                key: "systemMic",
                path: \.systemMic,
                first: false
            )
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14).strokeBorder(border, lineWidth: 1)
        }
    }

    private func sourceRow(name: String, note: String, app: DefaultCallApp?, identifier: String, key: String, path: WritableKeyPath<SourceToggles, Bool>, first: Bool) -> some View {
        let enabled = snapshot?.settings.sources[keyPath: path] ?? false
        return VStack(spacing: 0) {
            Rectangle()
                .fill(first ? Color.clear : Color(hex: 0xEBEBF5, opacity: contrast == .increased ? 0.5 : 0.1))
                .frame(height: 1)
                .accessibilityHidden(true)
            HStack(spacing: 10) {
                Group {
                    if let app {
                        CallAppIcon(app: app, size: 20)
                    } else {
                        DesignIcon(name: "mic", size: 18, color: Color(hex: 0xD6D6DC))
                    }
                }
                .frame(width: 20, height: 20)
                Text(name)
                    .lineLimit(1)
                    .fixedSize()
                if !note.isEmpty {
                    Text(note)
                        .font(.system(size: 11))
                        .foregroundStyle(contrast == .increased ? Color.white.opacity(0.92) : Design.tertiary)
                        .lineLimit(1)
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 0)
                DesignSwitch(label: name, identifier: identifier, isOn: enabled) {
                    client.setSource(key, path: path, enabled: !enabled)
                }
                .accessibilityHint(note)
                .disabled(!online)
            }
            .frame(height: 33)
        }
    }

    private var defaultCallApp: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Default call app")
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                Button {
                    if menuOpen {
                        closeMenu()
                    } else {
                        menuOpen = true
                        focusedItem = snapshot?.defaultApp
                    }
                } label: {
                    HStack(spacing: 7) {
                        if let app = snapshot?.defaultApp {
                            CallAppIcon(app: app, size: 18)
                            Text(app.title)
                        } else {
                            Text(online ? "None" : "Unknown")
                        }
                        DesignIcon(name: "chevrons", size: 16)
                    }
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 6)
                    .frame(height: 30)
                    .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 9))
                    .overlay {
                        RoundedRectangle(cornerRadius: 9).strokeBorder(border, lineWidth: 1)
                    }
                }
                .buttonStyle(DesignButtonStyle(radius: 9))
                .focused($defaultButtonFocused)
                .disabled(!online || snapshot?.enabledCallApps.isEmpty != false)
                .accessibilityLabel("Default call app")
                .accessibilityValue(snapshot?.defaultApp?.title ?? (online ? "None" : "Unknown"))
                .accessibilityIdentifier("default-call-app")
                .background {
                    MenuHitRegion(identifier: "default-call-app")
                }
            }
            .padding(.leading, 8)

            Text("With no call or meeting, Smart Call starts one here.")
                .font(.system(size: 11))
                .foregroundStyle(secondary)
                .frame(height: 15, alignment: .leading)
                .padding(.horizontal, 8)
        }
        .overlay(alignment: .topTrailing) {
            if menuOpen, let s = snapshot {
                VStack(spacing: 0) {
                    ForEach(s.enabledCallApps) { app in
                        let selected = s.defaultApp == app
                        Button {
                            client.setDefaultApp(app)
                            closeMenu()
                        } label: {
                            HStack(spacing: 8) {
                                DesignIcon(name: "check", size: 13)
                                    .opacity(selected ? 1 : 0)
                                CallAppIcon(app: app, size: 18)
                                Text(app.title)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 8)
                            .frame(width: 204, height: 28)
                            .background(
                                selected ? Color.white.opacity(0.12) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 7)
                            )
                        }
                        .buttonStyle(DesignButtonStyle(radius: 7))
                        .focused($focusedItem, equals: app)
                        .accessibilityLabel(app.title)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("default-call-app-\(app.rawValue)")
                        .onKeyPress(.downArrow) {
                            moveFocus(by: 1)
                            return .handled
                        }
                        .onKeyPress(.upArrow) {
                            moveFocus(by: -1)
                            return .handled
                        }
                    }
                }
                .padding(5)
                .frame(width: 214)
                .background(Color(hex: 0x323237), in: RoundedRectangle(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color.white.opacity(contrast == .increased ? 0.8 : 0.22), lineWidth: contrast == .increased ? 1 : 0.5)
                        .allowsHitTesting(false)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 12.25)
                        .stroke(Color.black.opacity(0.6), lineWidth: 0.5)
                        .padding(-0.25)
                        .allowsHitTesting(false)
                }
                .shadow(color: .black.opacity(0.5), radius: 16, x: 0, y: 12)
                .background { MenuHitRegion(identifier: "menu") }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Default call app")
                .offset(y: 35)
            }
        }
    }

    private func closeMenu() {
        menuOpen = false
        focusedItem = nil
        defaultButtonFocused = true
    }

    private func moveFocus(by offset: Int) {
        guard let apps = snapshot?.enabledCallApps, !apps.isEmpty else { return }
        let current = focusedItem.flatMap { apps.firstIndex(of: $0) } ?? 0
        focusedItem = apps[(current + offset + apps.count) % apps.count]
    }

    private var calendar: some View {
        let enabled = snapshot?.settings.sources.calendar ?? false
        return VStack(spacing: 8) {
            HStack {
                Text("Show Join before a meeting")
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                DesignSwitch(label: "Show Join before a meeting", identifier: "source-calendar", isOn: enabled) {
                    client.setSource("calendar", path: \.calendar, enabled: !enabled)
                }
                .disabled(!online)
            }
            .padding(.leading, 8)
            .padding(.trailing, 12)
            .frame(height: 20)

            HStack(spacing: 0) {
                ForEach([5, 10, 15, 30], id: \.self) { minutes in
                    let selected = snapshot?.settings.calendarLookaheadMinutes == minutes
                    Button {
                        client.setLookahead(minutes)
                    } label: {
                        Text("\(minutes) min")
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .background(selected ? Design.selected : Color.clear, in: Capsule())
                            .overlay {
                                Capsule().strokeBorder(selected && contrast == .increased ? Color.white : .clear, lineWidth: 1)
                            }
                    }
                    .buttonStyle(DesignButtonStyle(radius: 14))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("lookahead-\(minutes)")
                }
            }
            .padding(3)
            .background(Color.black.opacity(0.28), in: Capsule())
            .overlay { Capsule().strokeBorder(border, lineWidth: 1) }
            .opacity(enabled ? 1 : 0.45)
            .disabled(!enabled || !online)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Minutes before a meeting")
        }
    }

    private var selectedTest: String? {
        guard let s = snapshot else { return nil }
        switch s.keys.smartCall {
        case "start": return "start"
        case "join": return "idle"
        case "answer": return "incoming"
        case "leave": return "active"
        default: return nil
        }
    }

    private var testKeys: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Test key states")
                .frame(height: 18)
                .padding(.horizontal, 8)

            VStack(spacing: 14) {
                HStack(spacing: 0) {
                    testTab("start", title: "Start")
                    testTab("idle", title: "Join")
                    testTab("incoming", title: "Incoming")
                    testTab("active", title: "In call")
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Call state to test")

                HStack(spacing: 14) {
                    testKey(callAsset, name: "Call action", kind: "call")
                    testKey(micAsset, name: "Mute mic", kind: "mic")
                    testKey(cameraAsset, name: "Camera", kind: "cam")
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.top, 3)
            .padding(.horizontal, 3)
            .padding(.bottom, 14)
            .background(Color.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14).strokeBorder(border, lineWidth: 1)
            }
        }
    }

    private func testTab(_ id: String, title: String) -> some View {
        let selected = selectedTest == id
        return Button {
            selectTest(id)
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .background(selected ? Design.selected : Color.clear, in: RoundedRectangle(cornerRadius: 11))
                .overlay {
                    RoundedRectangle(cornerRadius: 11)
                        .strokeBorder(selected && contrast == .increased ? Color.white : .clear, lineWidth: 1)
                }
        }
        .buttonStyle(DesignButtonStyle(radius: 11))
        .disabled(!online)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(id == "incoming" ? "Press again to show the next app" : "Shows this state on the Stream Deck")
        .accessibilityIdentifier("test-\(id)")
    }

    private func selectTest(_ id: String) {
        guard let s = snapshot else { return }
        let current = client.testScene
        let incoming = current.map { $0.hasPrefix("incoming-") } ?? (s.status == "incoming")

        switch id {
        case "start", "idle":
            client.startTesting(id)
        case "incoming":
            let cycle = ["facetime", "iphone", "meet", "zoom", "teams", "slack", "discord", "telegram", "whatsapp"]
            var next = cycle[0]
            if incoming {
                let app: String
                if let current {
                    app = String(current.dropFirst("incoming-".count))
                } else {
                    app = s.isIPhone ? "iphone" : (s.callApp?.rawValue ?? "facetime")
                }
                let index = cycle.firstIndex(of: app) ?? -1
                next = cycle[(index + 1) % cycle.count]
            }
            client.startTesting("incoming-\(next)")
        case "active":
            if let current, current.hasSuffix("-live") || current == "meet-muted" {
                return
            }
            if incoming {
                let app: DefaultCallApp?
                if let current {
                    let name = String(current.dropFirst("incoming-".count))
                    app = DefaultCallApp(rawValue: name == "iphone" ? "facetime" : name)
                } else {
                    app = s.callApp
                }
                client.startTesting(app?.livePreview ?? "meet-live")
            } else {
                client.startTesting("meet-live")
            }
        default:
            break
        }
    }

    private var callAsset: String {
        guard let s = snapshot else { return "call-offline" }
        switch s.keys.smartCall {
        case "leave": return "call-leave"
        case "answer": return "call-answer-\((s.callApp ?? .meet).rawValue)"
        case "start":
            if let app = s.defaultApp { return "call-start-\(app.rawValue)" }
            return "call-offline"
        default: return "call-join"
        }
    }

    private var micAsset: String {
        guard let s = snapshot else { return "mic-offline" }
        switch s.keys.mic {
        case "muted": return "mic-muted"
        case "system-muted": return "mic-system-muted"
        default: return "mic-unmuted"
        }
    }

    private var cameraAsset: String {
        guard let s = snapshot else { return "camera-offline" }
        switch s.keys.camera {
        case "on": return "camera-on"
        case "off": return "camera-off"
        default: return "camera-idle"
        }
    }

    private func testKey(_ asset: String, name: String, kind: String) -> some View {
        Button {
            pressTestKey(kind)
        } label: {
            Group {
                if let image = DesignResources.image(asset + ".png", directory: "Keys") {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                } else {
                    Color.black
                }
            }
            .frame(width: 84, height: 84)
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: 13))
            .overlay {
                RoundedRectangle(cornerRadius: 13.5)
                    .stroke(Color.white.opacity(contrast == .increased ? 0.8 : 0.14), lineWidth: 1)
                    .padding(-0.5)
                    .allowsHitTesting(false)
            }
        }
        .buttonStyle(DesignButtonStyle(radius: 13))
        .disabled(!online || nextTestScene(kind) == nil)
        .accessibilityLabel(name)
        .accessibilityValue(assetDescription(asset))
        .accessibilityHint("Changes the test state")
    }

    private func assetDescription(_ asset: String) -> String {
        if asset.hasSuffix("-offline") { return "Offline" }
        if asset.hasPrefix("call-answer-") {
            let app = DefaultCallApp(rawValue: String(asset.dropFirst("call-answer-".count)))
            return "Answer \(app?.callTitle ?? "call")"
        }
        if asset.hasPrefix("call-start-") {
            let app = DefaultCallApp(rawValue: String(asset.dropFirst("call-start-".count)))
            return "Start \(app?.callTitle ?? "call")"
        }
        switch asset {
        case "call-leave": return "Leave call"
        case "call-join": return "Join meeting"
        case "mic-muted": return "Mic muted"
        case "mic-system-muted": return "System mic muted"
        case "mic-unmuted": return "Mic on"
        case "camera-on": return "Camera on"
        case "camera-off": return "Camera off"
        case "camera-idle": return "Camera inactive"
        default: return ""
        }
    }

    // Test keys only switch preview scenes; they never send commands to a real call.
    private func nextTestScene(_ kind: String) -> String? {
        guard let s = snapshot else { return nil }
        switch kind {
        case "call":
            switch s.keys.smartCall {
            case "leave": return "start"
            case "answer": return (s.callApp ?? .meet).livePreview
            default: return "meet-live"
            }
        case "mic":
            if s.status == "in-call" {
                if s.micMuted {
                    if s.source == "meet" { return "meet-live" }
                    return "meet-live"
                }
                return s.source == "slack" ? "slack-live" : "meet-muted"
            }
            if s.status == "idle" {
                if s.keys.mic == "system-muted" {
                    return s.keys.smartCall == "start" ? "start" : "idle"
                }
                return "idle-system-muted"
            }
            return nil
        case "cam":
            guard s.status == "in-call", s.cameraAvailable else { return nil }
            if s.cameraOff { return "meet-live" }
            return s.source == "teams" ? "teams-live" : "meet-muted"
        default:
            return nil
        }
    }

    private func pressTestKey(_ kind: String) {
        guard let scene = nextTestScene(kind) else { return }
        client.startTesting(scene)
    }
}

// Tracks the menu and its trigger so clicking elsewhere dismisses the menu.
@MainActor
private enum MenuRegions {
    static var views: [String: WeakView] = [:]

    final class WeakView {
        weak var view: NSView?
        init(_ view: NSView) { self.view = view }
    }
}

private struct MenuHitRegion: NSViewRepresentable {
    let identifier: String

    func makeNSView(context: Context) -> NSView {
        let view = PassthroughView()
        MenuRegions.views[identifier] = MenuRegions.WeakView(view)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        MenuRegions.views[identifier] = MenuRegions.WeakView(view)
    }

    private final class PassthroughView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

private struct OutsideClickMonitor: NSViewRepresentable {
    let enabled: Bool
    let dismiss: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.enabled = enabled
        context.coordinator.dismiss = dismiss
        context.coordinator.install()
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        coordinator.remove()
    }

    @MainActor
    final class Coordinator {
        weak var view: NSView?
        var enabled = false
        var dismiss: (() -> Void)?
        private var monitor: Any?

        func install() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                guard let self, self.enabled else { return event }
                let inside = MenuRegions.views.values.contains { weakView in
                    guard let region = weakView.view, let window = region.window,
                          event.window === window else { return false }
                    let point = region.convert(event.locationInWindow, from: nil)
                    return region.bounds.contains(point)
                }
                if !inside { self.dismiss?() }
                return event
            }
        }

        func remove() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}
