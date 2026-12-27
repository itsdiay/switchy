import ApplicationServices
import AppKit
import Foundation
import SwitchyWatcherCore

struct Incoming: Codable {
    var app: String
    var label: String
    var via: String? = nil
    var caller: String? = nil
}

struct ActiveCall: Codable {
    var app: String
    var micMuted: Bool
    var cameraOff: Bool
    var startedAt: Double
    var label: String
    var via: String? = nil
    var caller: String? = nil
}

struct NativeState: Codable {
    var accessibilityTrusted: Bool
    var incoming: Incoming?
    var active: ActiveCall?
    var running: [String]
    var updatedAt: Double

    enum CodingKeys: String, CodingKey {
        case accessibilityTrusted, incoming, active, running, updatedAt
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(accessibilityTrusted, forKey: .accessibilityTrusted)
        try container.encode(incoming, forKey: .incoming)
        try container.encode(active, forKey: .active)
        try container.encode(running, forKey: .running)
        try container.encode(updatedAt, forKey: .updatedAt)
    }
}

var activeStartedAt: [String: Double] = [:]
var lastIncomingApp: String?
var lastActiveApp: String?

func nowMs() -> Double {
    Date().timeIntervalSince1970 * 1000
}

func notificationRoots() -> [AXUIElement] {
    notificationBundles.compactMap { AX.appElement(bundleId: $0) }
}

func appRoots(_ profile: AppProfile) -> [AXUIElement] {
    profile.bundles.compactMap { AX.appElement(bundleId: $0) }
}

/// The supported apps that are open. Needs no permission.
func runningApps() -> [String] {
    profiles.filter { profile in
        profile.ownBundles.contains { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
    }.map(\.id)
}

func continuityLabel(in root: AXUIElement) -> String {
    if AX.treeContains(root, needles: ["iphone", "cellular", "continuity"]) {
        return "iPhone Call"
    }
    return "FaceTime"
}


var rememberedCallers: [String: String] = [:]

func callerName(in root: AXUIElement, incoming: Bool) -> String? {
    var texts: [String] = []
    AX.walk(root, limit: 800) { element in
        let role = AX.role(element)
        if role == "AXStaticText" || role == "AXWindow" {
            let value = role == "AXWindow"
                ? AX.string(element, kAXTitleAttribute as String)
                : AX.string(element, kAXValueAttribute as String)
            if !value.isEmpty { texts.append(value) }
        }
        return false
    }
    let generic: Set<String> = [
        "facetime", "facetime audio", "facetime video", "iphone", "from iphone", "iphone call",
        "incoming call", "incoming", "incoming video call", "incoming voice call",
        "incoming audio call", "incoming facetime", "incoming facetime call",
        "incoming facetime audio", "incoming facetime video", "incoming whatsapp call",
        "incoming telegram call", "incoming zoom call", "incoming teams call",
        "accept", "answer", "decline", "mute", "unmute", "end", "end call",
        "zoom", "zoom meeting", "slack", "slack huddle", "discord", "telegram",
        "whatsapp", "microsoft teams", "teams", "ringing", "calling", "calling…",
        "connecting", "connecting…", "notification center", "close", "mobile",
        "voice call", "video call", "whatsapp voice call", "whatsapp video call",
        "incoming discord call", "call", "join", "leave", "camera", "video",
    ]
    for text in texts {
        let patterns = [
            #"^(.+?) is calling(?: you)?[.!…]*$"#,
            #"^(.+?) is inviting you(?: to .*)?$"#,
            #"^(?:Incoming (?:FaceTime |WhatsApp |Telegram |Zoom |Teams |Discord )?(?:audio |video |voice )?call|Call) from (.+)$"#,
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            if let match = regex.firstMatch(in: text, range: range),
               let captured = Range(match.range(at: 1), in: text) {
                let name = text[captured].trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty && !generic.contains(name.lowercased()) { return name }
            }
        }
    }
    // Only infer a bare name from a small call window, never from a chat history.
    if texts.count <= 8 {
        for text in texts {
            let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = name.lowercased()
            if name.isEmpty || name.count > 60 || generic.contains(lower) { continue }
            if lower.contains("incoming") || lower.contains("facetime") || lower.contains("iphone") { continue }
            if name.range(of: #"^\d{1,2}:\d{2}(:\d{2})?$"#, options: .regularExpression) != nil { continue }
            if lower.hasPrefix("http") { continue }
            if incoming || texts.contains(where: { $0.range(of: #"^\d{1,2}:\d{2}(:\d{2})?$"#, options: .regularExpression) != nil }) {
                return name
            }
        }
    }
    return nil
}

func makeIncoming(_ app: String, _ label: String, _ root: AXUIElement) -> Incoming {
    let caller = callerName(in: root, incoming: true)
    if let caller { rememberedCallers[app] = caller }
    return Incoming(app: app, label: label, via: app == "facetime" && label == "iPhone Call" ? "iphone" : nil, caller: caller)
}

func detectIncoming() -> Incoming? {
    for root in notificationRoots() {
        for profile in profiles {
            if AX.findButton(in: root, matching: profile.answerButtons) != nil,
               AX.treeContains(root, needles: profile.bannerNeedles) {
                let label = profile.id == "facetime" ? continuityLabel(in: root) : profile.label
                lastIncomingApp = profile.id
                return makeIncoming(profile.id, label, root)
            }
        }
    }

    for profile in profiles {
        for root in appRoots(profile) {
            let hasAnswer = AX.findButton(in: root, matching: profile.answerButtons) != nil
            let looksIncoming = profile.id == "facetime" || AX.treeContains(root, needles: profile.incomingNeedles)
            if hasAnswer && looksIncoming {
                let label = profile.id == "facetime" ? continuityLabel(in: root) : profile.label
                lastIncomingApp = profile.id
                return makeIncoming(profile.id, label, root)
            }
        }
    }

    for bundle in continuityBundles {
        if let root = AX.appElement(bundleId: bundle),
           AX.findButton(in: root, matching: ["accept", "answer"]) != nil {
            lastIncomingApp = "facetime"
            return makeIncoming("facetime", continuityLabel(in: root), root)
        }
    }

    lastIncomingApp = nil
    return nil
}

func detectActive() -> ActiveCall? {
    for profile in profiles {
        for root in appRoots(profile) {
            let ringing = AX.findButton(in: root, matching: profile.answerButtons) != nil
                && (profile.id == "facetime" || AX.treeContains(root, needles: profile.incomingNeedles))
            if ringing { continue }
            let buttons = AX.buttonLabels(in: root)
            let tree = AX.treeLabels(in: root)
            let inCall = CallMatching.looksInCall(buttonLabels: buttons, treeLabels: tree, profile: profile)
            if inCall {
                let started = activeStartedAt[profile.id] ?? nowMs()
                activeStartedAt[profile.id] = started
                lastActiveApp = profile.id
                let label = profile.id == "facetime" ? continuityLabel(in: root) : profile.label
                let caller = rememberedCallers[profile.id] ?? callerName(in: root, incoming: false)
                if let caller { rememberedCallers[profile.id] = caller }
                return ActiveCall(
                    app: profile.id,
                    micMuted: CallMatching.looksMuted(buttons),
                    cameraOff: CallMatching.looksCameraOff(buttons),
                    startedAt: started,
                    label: label,
                    via: profile.id == "facetime" && label == "iPhone Call" ? "iphone" : nil,
                    caller: caller
                )
            }
        }
        activeStartedAt[profile.id] = nil
        if lastIncomingApp != profile.id { rememberedCallers[profile.id] = nil }
    }
    lastActiveApp = nil
    return nil
}

func profile(for id: String?) -> AppProfile? {
    guard let id else { return nil }
    return profiles.first(where: { $0.id == id })
}

func logAction(app: String, command: String, label: String, method: String, status: String) {
    let line = "SwitchyWatcher action app=\(app) command=\(command) label=\"\(label)\" method=\(method) status=\(status)\n"
    if let data = line.data(using: .utf8) {
        FileHandle.standardError.write(data)
    }
}

@discardableResult
func activateButton(_ button: AXUIElement, app: String, command: String) -> Bool {
    let result = AX.activate(button)
    logAction(
        app: app,
        command: command,
        label: result.label,
        method: result.method,
        status: result.success ? "ok \(result.detail)" : "error \(result.detail)"
    )
    return result.success
}

func slackNames(for command: String) -> Set<String>? {
    switch command {
    case "toggleMic":
        return CallMatching.slackHuddleMicToggleNames
    case "muteMic":
        return CallMatching.slackHuddleMicMuteNames
    case "toggleCamera":
        return CallMatching.slackHuddleCameraToggleNames
    case "turnCameraOff":
        return CallMatching.slackHuddleCameraOffNames
    case "leaveCall":
        return CallMatching.slackHuddleLeaveNames
    default:
        return nil
    }
}

/// Slack huddle actions stay inside the huddle window or docked huddle
/// container and match exact control names, so main-window buttons such as
/// "Record video clip" are never pressed.
@discardableResult
func pressSlackHuddle(command: String) -> Bool {
    guard let names = slackNames(for: command) else { return false }
    let roots = AX.slackHuddleRoots()
    if roots.isEmpty {
        logAction(app: "slack", command: command, label: "", method: "none", status: "error huddle-not-found")
        return false
    }
    for root in roots {
        if let button = AX.findButton(in: root, exactNames: names) {
            return activateButton(button, app: "slack", command: command)
        }
    }
    logAction(app: "slack", command: command, label: "", method: "none", status: "error button-not-found")
    return false
}

func pressIncoming() {
    var scan = profiles
    if let preferred = profile(for: lastIncomingApp) {
        scan = [preferred] + profiles.filter { $0.id != preferred.id }
    }

    for root in notificationRoots() {
        for item in scan {
            if let button = AX.findButton(in: root, matching: item.answerButtons),
               AX.treeContains(root, needles: item.bannerNeedles) {
                _ = activateButton(button, app: item.id, command: "answerCall")
                return
            }
        }
    }
    for item in scan {
        for root in appRoots(item) {
            if let button = AX.findButton(in: root, matching: item.answerButtons) {
                _ = activateButton(button, app: item.id, command: "answerCall")
                return
            }
        }
    }
    logAction(app: lastIncomingApp ?? "unknown", command: "answerCall", label: "", method: "none", status: "error button-not-found")
}

func pressActive(_ needlesFor: (AppProfile) -> [String], command: String) {
    let preferred = profile(for: lastActiveApp)
    var scan = profiles
    if let preferred {
        scan = [preferred] + profiles.filter { $0.id != preferred.id }
    }
    if lastActiveApp == "slack" {
        _ = pressSlackHuddle(command: command)
        return
    }
    for item in scan {
        if item.id == "slack" {
            if lastActiveApp == nil, pressSlackHuddle(command: command) { return }
            continue
        }
        for root in appRoots(item) {
            if let button = AX.findButton(in: root, matching: needlesFor(item)) {
                _ = activateButton(button, app: item.id, command: command)
                return
            }
        }
    }
    logAction(app: lastActiveApp ?? "unknown", command: command, label: "", method: "none", status: "error button-not-found")
}

/// Presses only a button whose label says it turns the camera off, and only in
/// the app that has the call, so it can never turn a camera on.
func turnActiveCameraOff() {
    guard let item = profile(for: lastActiveApp) else {
        logAction(app: "unknown", command: "turnCameraOff", label: "", method: "none", status: "error no-active-call")
        return
    }
    if item.id == "slack" {
        _ = pressSlackHuddle(command: "turnCameraOff")
        return
    }
    for root in appRoots(item) {
        if let button = AX.findButton(in: root, matching: turnCameraOffButtons) {
            _ = activateButton(button, app: item.id, command: "turnCameraOff")
            return
        }
    }
    logAction(app: item.id, command: "turnCameraOff", label: "", method: "none", status: "error button-not-found")
}

/// Presses only a button that mutes the mic, and only in the app that has the
/// call, so it can never unmute.
func muteActiveMic() {
    guard let item = profile(for: lastActiveApp) else {
        logAction(app: "unknown", command: "muteMic", label: "", method: "none", status: "error no-active-call")
        return
    }
    if item.id == "slack" {
        _ = pressSlackHuddle(command: "muteMic")
        return
    }
    for root in appRoots(item) {
        var button: AXUIElement?
        AX.walk(root) { element in
            guard AX.role(element) == "AXButton", AX.labels(element).contains(where: CallMatching.isMuteMicLabel) else { return false }
            button = element
            return true
        }
        if let button {
            _ = activateButton(button, app: item.id, command: "muteMic")
            return
        }
    }
    logAction(app: item.id, command: "muteMic", label: "", method: "none", status: "error button-not-found")
}

func handleCommand(_ command: String) {
    switch command {
    case "answerCall":
        pressIncoming()
    case "toggleMic":
        pressActive({ $0.muteButtons }, command: "toggleMic")
    case "muteMic":
        muteActiveMic()
    case "toggleCamera":
        pressActive({ $0.cameraButtons }, command: "toggleCamera")
    case "turnCameraOff":
        turnActiveCameraOff()
    case "leaveCall":
        pressActive({ $0.leaveButtons }, command: "leaveCall")
    default:
        break
    }
}

/// macOS judges a helper by the program that started it, which is node for the background service.
/// This starts the helper again in the same process as its own program, so the permission given to
/// SwitchyWatcher is the one that counts. It only returns if macOS no longer offers this.
func standForItself() {
    let mark = "SWITCHY_WATCHER_STANDS_ALONE"
    guard getenv(mark) == nil, let path = Bundle.main.executablePath,
          let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_spawnattrs_setdisclaim")
    else { return }
    typealias Disclaim = @convention(c) (UnsafeMutablePointer<posix_spawnattr_t?>, Int32) -> Int32
    var attributes: posix_spawnattr_t?
    posix_spawnattr_init(&attributes)
    defer { posix_spawnattr_destroy(&attributes) }
    posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETEXEC))
    guard unsafeBitCast(symbol, to: Disclaim.self)(&attributes, 1) == 0 else { return }
    let surroundings = ProcessInfo.processInfo.environment.merging([mark: "1"]) { _, new in new }
    posix_spawn(nil, path, nil, &attributes, CommandLine.unsafeArgv, surroundings.map { strdup("\($0)=\($1)") } + [nil])
}

standForItself()

if CommandLine.arguments.contains("--check-accessibility") {
    print(AX.trusted(prompt: false) ? "true" : "false")
    exit(0)
}

if CommandLine.arguments.contains("--prompt-accessibility") {
    _ = AX.trusted(prompt: true)
    print(AX.trusted(prompt: false) ? "true" : "false")
    exit(0)
}

var lastJSON = ""

func publish() {
    let trusted = AX.trusted(prompt: false)
    let incoming = trusted ? detectIncoming() : nil
    let active = trusted ? detectActive() : nil
    let state = NativeState(
        accessibilityTrusted: trusted,
        incoming: incoming,
        active: active,
        running: runningApps(),
        updatedAt: nowMs()
    )
    let encoder = JSONEncoder()
    if let data = try? encoder.encode(state), let line = String(data: data, encoding: .utf8), line != lastJSON {
        lastJSON = line
        print(line)
        fflush(stdout)
    }
}

DispatchQueue.global(qos: .userInitiated).async {
    while let line = readLine() {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let command = object["command"] as? String else { continue }
        DispatchQueue.main.async {
            handleCommand(command)
            publish()
        }
    }
    // Whoever started this helper is gone.
    exit(0)
}

Timer.scheduledTimer(withTimeInterval: 0.45, repeats: true) { _ in
    publish()
}

publish()
RunLoop.main.run()
