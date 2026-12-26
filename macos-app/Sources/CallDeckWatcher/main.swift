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

let faceTimeBundle = "com.apple.FaceTime"
let slackBundle = "com.tinyspeck.slackmacgap"
let notificationBundles = [
    "com.apple.UserNotificationCenter",
    "com.apple.notificationcenterui",
]

var activeStartedAt: [String: Double] = [:]

func nowMs() -> Double {
    Date().timeIntervalSince1970 * 1000
}

func notificationRoots() -> [AXUIElement] {
    notificationBundles.compactMap { AX.appElement(bundleId: $0) }
}

func detectIncoming() -> Incoming? {
    for root in notificationRoots() {
        if AX.findButton(in: root, matching: ["accept", "answer"]) != nil,
           AX.treeContains(root, needles: ["facetime", "incoming"]) {
            return Incoming(app: "facetime", label: "FaceTime")
        }
        if AX.findButton(in: root, matching: ["join", "join huddle"]) != nil,
           AX.treeContains(root, needles: ["huddle", "slack"]) {
            return Incoming(app: "slack", label: "Slack huddle")
        }
    }

    if let faceTime = AX.appElement(bundleId: faceTimeBundle),
       AX.findButton(in: faceTime, matching: ["accept", "answer"]) != nil {
        return Incoming(app: "facetime", label: "FaceTime")
    }

    if let slack = AX.appElement(bundleId: slackBundle),
       AX.findButton(in: slack, matching: ["join huddle", "join"]) != nil,
       AX.treeContains(slack, needles: ["huddle"]) {
        return Incoming(app: "slack", label: "Slack huddle")
    }

    return nil
}

func buttonLooksMuted(_ root: AXUIElement) -> Bool {
    if AX.findButton(in: root, matching: ["unmute", "turn on microphone", "unmute microphone"]) != nil {
        return true
    }
    return false
}

func buttonLooksCameraOff(_ root: AXUIElement) -> Bool {
    AX.findButton(in: root, matching: ["turn on camera", "start video", "camera off"]) != nil
}

func detectActive() -> ActiveCall? {
    if let faceTime = AX.appElement(bundleId: faceTimeBundle) {
        let inCall = AX.findButton(in: faceTime, matching: ["end", "leave", "mute", "unmute"]) != nil
            && AX.treeContains(faceTime, needles: ["facetime", "mute", "end"])
        if inCall && AX.findButton(in: faceTime, matching: ["accept"]) == nil {
            let started = activeStartedAt["facetime"] ?? nowMs()
            activeStartedAt["facetime"] = started
            return ActiveCall(
                app: "facetime",
                micMuted: buttonLooksMuted(faceTime),
                cameraOff: buttonLooksCameraOff(faceTime),
                startedAt: started,
                label: "FaceTime"
            )
        }
    }
    activeStartedAt["facetime"] = nil

    if let slack = AX.appElement(bundleId: slackBundle) {
        let inHuddle = AX.treeContains(slack, needles: ["huddle"])
            && AX.findButton(in: slack, matching: ["leave", "leave huddle", "mute", "unmute"]) != nil
        if inHuddle {
            let started = activeStartedAt["slack"] ?? nowMs()
            activeStartedAt["slack"] = started
            return ActiveCall(
                app: "slack",
                micMuted: buttonLooksMuted(slack),
                cameraOff: buttonLooksCameraOff(slack),
                startedAt: started,
                label: "Slack huddle"
            )
        }
    }
    activeStartedAt["slack"] = nil
    return nil
}

func emit(_ state: NativeState) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = []
    if let data = try? encoder.encode(state), let line = String(data: data, encoding: .utf8) {
        print(line)
        fflush(stdout)
    }
}

func pressIncoming() {
    for root in notificationRoots() {
        if let button = AX.findButton(in: root, matching: ["accept", "answer", "join huddle", "join"]) {
            _ = AX.press(button)
            return
        }
    }
    if let faceTime = AX.appElement(bundleId: faceTimeBundle),
       let button = AX.findButton(in: faceTime, matching: ["accept", "answer"]) {
        _ = AX.press(button)
        return
    }
    if let slack = AX.appElement(bundleId: slackBundle),
       let button = AX.findButton(in: slack, matching: ["join huddle", "join"]) {
        _ = AX.press(button)
    }
}

func pressActive(_ needles: [String]) {
    if let faceTime = AX.appElement(bundleId: faceTimeBundle),
       let button = AX.findButton(in: faceTime, matching: needles) {
        _ = AX.press(button)
        return
    }
    if let slack = AX.appElement(bundleId: slackBundle),
       let button = AX.findButton(in: slack, matching: needles) {
        _ = AX.press(button)
    }
}

func handleCommand(_ command: String) {
    switch command {
    case "answerCall":
        pressIncoming()
    case "toggleMic":
        pressActive(["unmute", "mute", "microphone"])
    case "toggleCamera":
        pressActive(["turn on camera", "turn off camera", "camera", "video"])
    case "leaveCall":
        pressActive(["leave huddle", "leave", "end", "end call"])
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
