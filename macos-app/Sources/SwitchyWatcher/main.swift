import ApplicationServices
import AppKit
import Foundation

struct Incoming: Codable {
    var app: String
    var label: String
}

struct ActiveCall: Codable {
    var app: String
    var micMuted: Bool
    var cameraOff: Bool
    var startedAt: Double
    var label: String
}

struct NativeState: Codable {
    var accessibilityTrusted: Bool
    var incoming: Incoming?
    var active: ActiveCall?
    var updatedAt: Double

    enum CodingKeys: String, CodingKey {
        case accessibilityTrusted, incoming, active, updatedAt
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(accessibilityTrusted, forKey: .accessibilityTrusted)
        try container.encode(incoming, forKey: .incoming)
        try container.encode(active, forKey: .active)
        try container.encode(updatedAt, forKey: .updatedAt)
    }
}

struct AppProfile {
    let id: String
    let label: String
    let bundles: [String]
    let bannerNeedles: [String]
    let answerButtons: [String]
    let incomingNeedles: [String]
    let activeNeedles: [String]
    let activeButtons: [String]
    let muteButtons: [String]
    let cameraButtons: [String]
    let leaveButtons: [String]
}

let notificationBundles = [
    "com.apple.UserNotificationCenter",
    "com.apple.notificationcenterui",
]

let continuityBundles = [
    "com.apple.FaceTime",
    "com.apple.TelephonyUtilities",
    "com.apple.CallKit",
    "com.apple.calls.CallNotifications",
]

let profiles: [AppProfile] = [
    AppProfile(
        id: "facetime",
        label: "FaceTime",
        bundles: continuityBundles,
        bannerNeedles: ["facetime", "iphone", "continuity", "cellular"],
        answerButtons: ["accept", "answer"],
        incomingNeedles: ["facetime", "iphone", "cellular", "continuity"],
        activeNeedles: ["facetime", "mute", "end", "iphone", "call"],
        activeButtons: ["end", "leave", "mute", "unmute"],
        muteButtons: ["unmute", "mute", "microphone"],
        cameraButtons: ["turn on camera", "turn off camera", "camera", "video"],
        leaveButtons: ["end", "end call", "leave", "decline"]
    ),
    AppProfile(
        id: "slack",
        label: "Slack huddle",
        bundles: ["com.tinyspeck.slackmacgap"],
        bannerNeedles: ["huddle", "slack"],
        answerButtons: ["join huddle", "join"],
        incomingNeedles: ["huddle"],
        activeNeedles: ["huddle"],
        activeButtons: ["leave", "leave huddle", "mute", "unmute"],
        muteButtons: ["unmute", "mute", "microphone"],
        cameraButtons: ["turn on camera", "turn off camera", "camera", "video"],
        leaveButtons: ["leave huddle", "leave", "end"]
    ),
    AppProfile(
        id: "zoom",
        label: "Zoom",
        bundles: ["us.zoom.xos"],
        bannerNeedles: ["zoom"],
        answerButtons: ["accept", "answer", "admit"],
        incomingNeedles: ["incoming", "is calling", "inviting you", "zoom"],
        activeNeedles: ["zoom", "mute", "leave", "meeting", "participants"],
        activeButtons: ["mute", "unmute", "leave", "end", "stop video", "start video"],
        muteButtons: ["unmute", "mute", "mute audio", "unmute audio"],
        cameraButtons: ["start video", "stop video", "camera"],
        leaveButtons: ["leave meeting", "leave", "end meeting", "end"]
    ),
    AppProfile(
        id: "discord",
        label: "Discord",
        bundles: ["com.hnc.Discord"],
        bannerNeedles: ["discord"],
        answerButtons: ["accept", "answer", "join call"],
        incomingNeedles: ["incoming", "ringing", "voice call", "discord"],
        activeNeedles: ["voice connected", "disconnect", "mute", "call"],
        activeButtons: ["disconnect", "leave", "mute", "unmute", "video"],
        muteButtons: ["unmute", "mute", "microphone"],
        cameraButtons: ["turn on camera", "turn off camera", "camera", "video"],
        leaveButtons: ["disconnect", "leave call", "leave", "hang up"]
    ),
    AppProfile(
        id: "telegram",
        label: "Telegram",
        bundles: ["ru.keepcoder.Telegram", "com.tdesktop.Telegram", "org.telegram.desktop"],
        bannerNeedles: ["telegram"],
        answerButtons: ["accept", "answer"],
        incomingNeedles: ["incoming", "telegram", "voice call", "video call"],
        activeNeedles: ["telegram", "mute", "end call", "call"],
        activeButtons: ["end call", "end", "mute", "unmute", "camera"],
        muteButtons: ["unmute", "mute", "microphone"],
        cameraButtons: ["turn on camera", "turn off camera", "camera", "video"],
        leaveButtons: ["end call", "end", "hang up", "leave"]
    ),
    AppProfile(
        id: "whatsapp",
        label: "WhatsApp",
        bundles: ["net.whatsapp.WhatsApp", "WhatsApp"],
        bannerNeedles: ["whatsapp"],
        answerButtons: ["accept", "answer"],
        incomingNeedles: ["incoming", "whatsapp", "voice call", "video call"],
        activeNeedles: ["whatsapp", "mute", "end", "call"],
        activeButtons: ["end", "end call", "mute", "unmute", "video"],
        muteButtons: ["unmute", "mute", "microphone"],
        cameraButtons: ["turn on camera", "turn off camera", "camera", "video"],
        leaveButtons: ["end call", "end", "hang up", "leave"]
    ),
    AppProfile(
        id: "teams",
        label: "Microsoft Teams",
        bundles: ["com.microsoft.teams2", "com.microsoft.teams"],
        bannerNeedles: ["teams", "microsoft teams"],
        answerButtons: ["accept", "answer"],
        incomingNeedles: ["incoming", "teams", "is calling"],
        activeNeedles: ["teams", "mute", "leave", "meeting", "call"],
        activeButtons: ["mute", "unmute", "leave", "hang up", "camera"],
        muteButtons: ["unmute", "mute", "microphone"],
        cameraButtons: ["turn camera on", "turn camera off", "camera", "video"],
        leaveButtons: ["leave", "hang up", "end call", "end"]
    ),
]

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

func continuityLabel(in root: AXUIElement) -> String {
    if AX.treeContains(root, needles: ["iphone", "cellular", "continuity"]) {
        return "iPhone Call"
    }
    return "FaceTime"
}

func detectIncoming() -> Incoming? {
    for root in notificationRoots() {
        for profile in profiles {
            if AX.findButton(in: root, matching: profile.answerButtons) != nil,
               AX.treeContains(root, needles: profile.bannerNeedles) {
                let label = profile.id == "facetime" ? continuityLabel(in: root) : profile.label
                lastIncomingApp = profile.id
                return Incoming(app: profile.id, label: label)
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
                return Incoming(app: profile.id, label: label)
            }
        }
    }

    for bundle in continuityBundles {
        if let root = AX.appElement(bundleId: bundle),
           AX.findButton(in: root, matching: ["accept", "answer"]) != nil {
            lastIncomingApp = "facetime"
            return Incoming(app: "facetime", label: continuityLabel(in: root))
        }
    }

    lastIncomingApp = nil
    return nil
}

func buttonLooksMuted(_ root: AXUIElement) -> Bool {
    AX.findButton(in: root, matching: ["unmute", "turn on microphone", "unmute microphone", "unmute audio"]) != nil
}

func buttonLooksCameraOff(_ root: AXUIElement) -> Bool {
    AX.findButton(in: root, matching: ["turn on camera", "start video", "camera off", "turn camera on"]) != nil
}

func detectActive() -> ActiveCall? {
    for profile in profiles {
        for root in appRoots(profile) {
            let ringing = AX.findButton(in: root, matching: profile.answerButtons) != nil
                && (profile.id == "facetime" || AX.treeContains(root, needles: profile.incomingNeedles))
            if ringing { continue }
            let inCall = AX.findButton(in: root, matching: profile.activeButtons) != nil
                && AX.treeContains(root, needles: profile.activeNeedles)
            if inCall {
                let started = activeStartedAt[profile.id] ?? nowMs()
                activeStartedAt[profile.id] = started
                lastActiveApp = profile.id
                let label = profile.id == "facetime" ? continuityLabel(in: root) : profile.label
                return ActiveCall(
                    app: profile.id,
                    micMuted: buttonLooksMuted(root),
                    cameraOff: buttonLooksCameraOff(root),
                    startedAt: started,
                    label: label
                )
            }
        }
        activeStartedAt[profile.id] = nil
    }
    lastActiveApp = nil
    return nil
}

func profile(for id: String?) -> AppProfile? {
    guard let id else { return nil }
    return profiles.first(where: { $0.id == id })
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
                _ = AX.press(button)
                return
            }
        }
    }
    for item in scan {
        for root in appRoots(item) {
            if let button = AX.findButton(in: root, matching: item.answerButtons) {
                _ = AX.press(button)
                return
            }
        }
    }
}

func pressActive(_ needlesFor: (AppProfile) -> [String]) {
    let preferred = profile(for: lastActiveApp)
    var scan = profiles
    if let preferred {
        scan = [preferred] + profiles.filter { $0.id != preferred.id }
    }
    for item in scan {
        for root in appRoots(item) {
            if let button = AX.findButton(in: root, matching: needlesFor(item)) {
                _ = AX.press(button)
                return
            }
        }
    }
}

func handleCommand(_ command: String) {
    switch command {
    case "answerCall":
        pressIncoming()
    case "toggleMic":
        pressActive { $0.muteButtons }
    case "toggleCamera":
        pressActive { $0.cameraButtons }
    case "leaveCall":
        pressActive { $0.leaveButtons }
    default:
        break
    }
}

let trusted = AX.trusted(prompt: false)
var lastJSON = ""

func publish() {
    let incoming = trusted ? detectIncoming() : nil
    let active = trusted ? detectActive() : nil
    let state = NativeState(
        accessibilityTrusted: AX.trusted(prompt: false),
        incoming: incoming,
        active: active,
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
}

Timer.scheduledTimer(withTimeInterval: 0.45, repeats: true) { _ in
    publish()
}

publish()
RunLoop.main.run()
