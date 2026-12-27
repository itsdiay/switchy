import Foundation

/// Label matching for SwitchyWatcher's Accessibility scan.
/// Needles match whole words so "Send" is not treated as "end", and idle
/// chat actions such as "Start video call" never count as an active call.
public enum CallMatching {
    public static func normalize(_ label: String) -> String {
        label
            .lowercased()
            .replacingOccurrences(of: "…", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The visible control name, without a trailing shortcut such as "(⌘D)".
    public static func controlName(_ label: String) -> String {
        let text = normalize(label)
        return String(text.prefix { $0 != "(" && $0 != "," }).trimmingCharacters(in: .whitespaces)
    }

    /// True when `needle` appears in `label` as a whole word or phrase.
    public static func label(_ label: String, matches needle: String) -> Bool {
        let text = normalize(label)
        let phrase = normalize(needle)
        guard !text.isEmpty, !phrase.isEmpty else { return false }
        let escaped = NSRegularExpression.escapedPattern(for: phrase)
        let pattern = "(^|[^a-z0-9])\(escaped)([^a-z0-9]|$)"
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    public static func labels(_ labels: [String], matchAny needles: [String]) -> Bool {
        labels.contains { label in needles.contains { self.label(label, matches: $0) } }
    }

    public static func treeContains(_ labels: [String], needles: [String]) -> Bool {
        Self.labels(labels, matchAny: needles)
    }

    /// Buttons that start a call from an idle chat, not controls inside a call.
    public static func isCallInitiationLabel(_ raw: String) -> Bool {
        if isHangupLabel(raw) || isInCallMuteLabel(raw) { return false }
        let text = normalize(raw)
        let phrases = [
            "start video call", "start voice call", "start audio call",
            "start a video call", "start a voice call", "start an audio call",
            "start a call", "start call", "new call",
            "video call", "voice call", "audio call",
        ]
        if phrases.contains(where: { label(text, matches: $0) }) { return true }
        let name = controlName(text)
        // Telegram's chat header uses bare "Call" and "Video" to start a call.
        return name == "call" || name == "video"
    }

    /// Call-starting labels that must never be pressed as in-call camera/leave/mute.
    /// Bare "Video" is omitted so an in-call camera toggle can still be pressed.
    public static func isCallStartingLabel(_ raw: String) -> Bool {
        if isHangupLabel(raw) || isInCallMuteLabel(raw) { return false }
        let text = normalize(raw)
        let phrases = [
            "start video call", "start voice call", "start audio call",
            "start a video call", "start a voice call", "start an audio call",
            "start a call", "start call", "new call",
            "video call", "voice call", "audio call",
        ]
        if phrases.contains(where: { label(text, matches: $0) }) { return true }
        return controlName(text) == "call"
    }

    public static func isHangupLabel(_ raw: String) -> Bool {
        let name = controlName(raw)
        let exact: Set<String> = [
            "end", "end call", "end meeting", "hang up", "hangup",
            "leave", "leave call", "leave meeting", "leave huddle",
            "disconnect",
        ]
        if exact.contains(name) { return true }
        let prefixes = [
            "end call", "end meeting", "leave call", "leave meeting",
            "leave huddle", "hang up",
        ]
        return prefixes.contains { name.hasPrefix($0 + " ") }
    }

    /// Mic mute toggles used during a call, including WhatsApp's "mute on/off".
    public static func isInCallMuteLabel(_ raw: String) -> Bool {
        let text = normalize(raw)
        let name = controlName(text)
        if name == "mute" || name == "unmute" { return true }
        if name == "mute on" || name == "mute off" { return true }
        let prefixes = [
            "mute mic", "unmute mic", "mute audio", "unmute audio",
            "mute my audio", "unmute my audio", "mute my mic", "unmute my mic",
            "mute microphone", "unmute microphone",
            "turn off mic", "turn on mic",
            "turn off microphone", "turn on microphone",
        ]
        return prefixes.contains { name.hasPrefix($0) || text.hasPrefix($0) }
    }

    /// True for a button that mutes the mic: "Mute", "Mute (⌘D)", "Mute off".
    /// "Unmute", "Mute on", "Mute notifications" and "Mute all" are not.
    public static func isMuteMicLabel(_ label: String) -> Bool {
        let text = normalize(label)
        let name = controlName(text)
        if name == "mute" || name == "mute off" { return true }
        return muteMicLabels.contains { text.hasPrefix($0) || name.hasPrefix($0) }
    }

    public static func looksMuted(_ buttonLabels: [String]) -> Bool {
        buttonLabels.contains { raw in
            let name = controlName(raw)
            if name == "unmute" || name.hasPrefix("unmute ") || name == "mute on" { return true }
            return labels([raw], matchAny: [
                "turn on microphone", "unmute microphone", "unmute audio", "unmute mic",
            ])
        }
    }

    public static func looksCameraOff(_ buttonLabels: [String]) -> Bool {
        buttonLabels.contains { raw in
            if isCallInitiationLabel(raw) { return false }
            let name = controlName(raw)
            if name == "start video" || name == "start my video" { return true }
            return labels([raw], matchAny: [
                "turn on camera", "turn camera on", "camera off", "turn on your camera",
            ])
        }
    }

    public static func isJoinLabel(_ raw: String) -> Bool {
        let name = controlName(raw)
        return name == "join" || name == "join meeting" || name == "join audio" || name.hasPrefix("join ")
    }

    public static func matchingButtonLabel(in buttonLabels: [String], needles: [String], skippingInitiation: Bool = true) -> String? {
        buttonLabels.first { raw in
            if skippingInitiation && isCallStartingLabel(raw) { return false }
            return needles.contains { label(raw, matches: $0) }
        }
    }

    /// Exact Slack huddle control names. Broad needles such as "video" must
    /// never match main-window actions like "Record video clip".
    public static let slackHuddleMicToggleNames: Set<String> = [
        "mute microphone", "unmute microphone", "mute", "unmute",
    ]
    public static let slackHuddleMicMuteNames: Set<String> = [
        "mute microphone", "mute",
    ]
    public static let slackHuddleCameraToggleNames: Set<String> = [
        "turn on camera", "turn off camera",
    ]
    public static let slackHuddleCameraOffNames: Set<String> = [
        "turn off camera",
    ]
    public static let slackHuddleLeaveNames: Set<String> = [
        "leave", "leave huddle",
    ]
    public static let slackHuddleSurfaceNames: Set<String> = [
        "mute microphone", "unmute microphone",
        "turn on camera", "turn off camera",
        "leave huddle",
    ]

    public static func slackLabel(_ raw: String, matches names: Set<String>) -> Bool {
        names.contains(controlName(raw))
    }

    public static func slackLabels(_ labels: [String], match names: Set<String>) -> Bool {
        labels.contains { slackLabel($0, matches: names) }
    }

    /// True when a Slack window is the huddle mini-window or the main window
    /// while a huddle is docked in it. Window title alone is not enough: Slack
    /// huddle mini-windows are often titled just "Slack", and a channel named
    /// "huddle-test" is idle.
    public static func isSlackHuddleSurface(buttonLabels: [String]) -> Bool {
        if slackLabels(buttonLabels, match: slackHuddleSurfaceNames) { return true }
        return slackLabels(buttonLabels, match: slackHuddleLeaveNames)
            && slackLabels(buttonLabels, match: slackHuddleMicToggleNames)
    }

    /// Decide whether an app is in a call from its button and tree labels.
    public static func looksInCall(buttonLabels: [String], treeLabels: [String], profile: AppProfile) -> Bool {
        let hangup = buttonLabels.contains(where: isHangupLabel)
        let whatsAppMute = buttonLabels.contains { name in
            let control = controlName(name)
            return control == "mute on" || control == "mute off"
        }
        if hangup || whatsAppMute {
            return treeContains(treeLabels, needles: profile.activeNeedles)
        }

        // Idle chats expose Call / Video / Start video call, and Telegram's
        // "Unmute" restores notifications. Do not treat mute as in-call there.
        if buttonLabels.contains(where: isCallInitiationLabel) { return false }

        if profile.id == "zoom" {
            let joining = buttonLabels.contains(where: isJoinLabel)
            if joining { return false }
        }

        let mute = buttonLabels.contains(where: isInCallMuteLabel)
        let profileButton = matchingButtonLabel(in: buttonLabels, needles: profile.activeButtons) != nil
        guard mute || profileButton else { return false }
        return treeContains(treeLabels, needles: profile.activeNeedles)
    }
}
