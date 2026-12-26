import Foundation

struct SourceToggles: Codable {
    var meet: Bool
    var slack: Bool
    var facetime: Bool
    var systemMic: Bool
    var calendar: Bool
}

struct SettingsState: Codable {
    var sources: SourceToggles
    var calendarLookaheadMinutes: Int
    var browserApp: String
    var previewKeyStates: Bool
    var previewScene: String
}

struct HealthState: Codable {
    var daemon: Bool
    var plugin: Bool
    var extensionConnected: Bool
    var accessibility: Bool
    var calendar: Bool
    var watcher: Bool

    enum CodingKeys: String, CodingKey {
        case daemon, plugin, accessibility, calendar, watcher
        case extensionConnected = "extension"
    }
}

struct KeyStates: Codable {
    var mic: String
    var camera: String
    var smartCall: String
}

struct IncomingState: Codable {
    var app: String
    var label: String
}

struct MeetingState: Codable {
    var id: String
    var title: String
    var startMs: Double
    var endMs: Double
    var calendar: String
    var url: String
    var provider: String
}

struct Snapshot: Codable {
    var status: String
    var source: String
    var appLabel: String
    var durationMs: Double?
    var startedAt: Double?
    var incoming: IncomingState?
    var micMuted: Bool
    var cameraOff: Bool
    var cameraAvailable: Bool
    var micMode: String
    var smartCall: String
    var keys: KeyStates
    var health: HealthState
    var settings: SettingsState
    var nextMeeting: MeetingState?
    var preview: Bool
    var updatedAt: Double
}

struct SnapshotEnvelope: Codable {
    var type: String
    var snapshot: Snapshot?
    var ok: Bool?
    var error: String?
}

enum PreviewScene: String, CaseIterable, Identifiable {
    case idle
    case idleSystemMuted = "idle-system-muted"
    case meetLive = "meet-live"
    case meetMuted = "meet-muted"
    case incomingFaceTime = "incoming-facetime"
    case incomingSlack = "incoming-slack"
    case faceTimeLive = "facetime-live"
    case slackLive = "slack-live"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .idle: return "Idle"
        case .idleSystemMuted: return "System muted"
        case .meetLive: return "Meet live"
        case .meetMuted: return "Meet muted"
        case .incomingFaceTime: return "Incoming FaceTime"
        case .incomingSlack: return "Incoming Slack"
        case .faceTimeLive: return "FaceTime live"
        case .slackLive: return "Slack live"
        }
    }
}
