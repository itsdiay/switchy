public struct AppProfile {
    public let id: String
    public let label: String
    public let bundles: [String]
    public let bannerNeedles: [String]
    public let answerButtons: [String]
    public let incomingNeedles: [String]
    public let activeNeedles: [String]
    public let activeButtons: [String]
    public let muteButtons: [String]
    public let cameraButtons: [String]
    public let leaveButtons: [String]

    /// The app itself, without the macOS services that ring for FaceTime.
    public var ownBundles: [String] { id == "facetime" ? ["com.apple.FaceTime"] : bundles }
}

public let notificationBundles = [
    "com.apple.UserNotificationCenter",
    "com.apple.notificationcenterui",
]

public let continuityBundles = [
    "com.apple.FaceTime",
    "com.apple.TelephonyUtilities",
    "com.apple.CallKit",
    "com.apple.calls.CallNotifications",
]

public let muteMicLabels = ["mute mic", "mute audio", "mute my audio", "mute my mic", "turn off mic"]

public let turnCameraOffButtons = ["turn off camera", "turn camera off", "turn off video", "stop video"]

public let profiles: [AppProfile] = [
    AppProfile(
        id: "facetime",
        label: "FaceTime",
        bundles: continuityBundles,
        bannerNeedles: ["facetime", "iphone", "continuity", "cellular"],
        answerButtons: ["accept", "answer"],
        incomingNeedles: ["facetime", "iphone", "cellular", "continuity"],
        activeNeedles: ["facetime", "mute", "end", "iphone", "call"],
        activeButtons: ["end", "end call", "leave", "leave call", "mute", "unmute", "hang up"],
        muteButtons: ["unmute", "mute", "microphone"],
        cameraButtons: ["turn on camera", "turn off camera", "camera", "video"],
        leaveButtons: ["end", "end call", "leave", "leave call", "hang up", "decline"]
    ),
    AppProfile(
        id: "slack",
        label: "Slack huddle",
        bundles: ["com.tinyspeck.slackmacgap"],
        bannerNeedles: ["huddle", "slack"],
        answerButtons: ["join huddle", "join"],
        incomingNeedles: ["huddle"],
        activeNeedles: ["huddle"],
        activeButtons: ["leave huddle", "leave", "mute", "unmute"],
        muteButtons: ["unmute microphone", "mute microphone", "unmute", "mute"],
        cameraButtons: ["turn on camera", "turn off camera"],
        leaveButtons: ["leave huddle", "leave"]
    ),
    AppProfile(
        id: "zoom",
        label: "Zoom",
        bundles: ["us.zoom.xos"],
        bannerNeedles: ["zoom"],
        answerButtons: ["accept", "answer", "admit"],
        incomingNeedles: ["incoming", "is calling", "inviting you", "zoom"],
        activeNeedles: ["zoom", "mute", "leave", "meeting", "participants"],
        activeButtons: ["mute", "unmute", "leave", "leave meeting", "end", "end meeting", "stop video"],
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
        activeButtons: ["disconnect", "leave call", "mute", "unmute"],
        muteButtons: ["unmute", "mute", "microphone"],
        cameraButtons: ["turn on camera", "turn off camera", "turn on your camera", "camera", "video"],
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
        activeButtons: ["end call", "end", "mute", "unmute"],
        muteButtons: ["unmute", "mute", "microphone"],
        cameraButtons: ["turn on camera", "turn off camera", "camera"],
        leaveButtons: ["end call", "end", "hang up", "leave call"]
    ),
    AppProfile(
        id: "whatsapp",
        label: "WhatsApp",
        bundles: ["net.whatsapp.WhatsApp", "WhatsApp"],
        bannerNeedles: ["whatsapp"],
        answerButtons: ["accept", "answer"],
        incomingNeedles: ["incoming", "whatsapp", "voice call", "video call"],
        activeNeedles: ["whatsapp", "mute", "end", "call", "leave call"],
        activeButtons: ["leave call", "end call", "end", "hang up", "mute", "unmute", "mute on", "mute off"],
        muteButtons: ["unmute", "mute", "mute on", "mute off", "microphone"],
        cameraButtons: ["turn on camera", "turn off camera", "camera"],
        leaveButtons: ["leave call", "end call", "end", "hang up"]
    ),
    AppProfile(
        id: "teams",
        label: "Microsoft Teams",
        bundles: ["com.microsoft.teams2", "com.microsoft.teams"],
        bannerNeedles: ["teams", "microsoft teams"],
        answerButtons: ["accept", "answer"],
        incomingNeedles: ["incoming", "teams", "is calling"],
        activeNeedles: ["teams", "mute", "leave", "meeting", "call"],
        activeButtons: ["mute", "unmute", "leave", "hang up", "end call"],
        muteButtons: ["unmute", "mute", "microphone"],
        cameraButtons: ["turn camera on", "turn camera off", "camera", "video"],
        leaveButtons: ["leave", "hang up", "end call", "end"]
    ),
]
