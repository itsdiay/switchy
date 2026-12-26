import Foundation

struct SourceToggles: Codable {
    var meet: Bool
    var slack: Bool
    var facetime: Bool
    var zoom: Bool
    var discord: Bool
    var telegram: Bool
    var whatsapp: Bool
    var teams: Bool
    var systemMic: Bool
    var calendar: Bool

    static let allEnabled = SourceToggles(
        meet: true,
        slack: true,
        facetime: true,
        zoom: true,
        discord: true,
        telegram: true,
        whatsapp: true,
        teams: true,
        systemMic: true,
        calendar: true
    )

    init(
        meet: Bool,
        slack: Bool,
        facetime: Bool,
        zoom: Bool,
        discord: Bool,
        telegram: Bool,
        whatsapp: Bool,
        teams: Bool,
        systemMic: Bool,
        calendar: Bool
    ) {
        self.meet = meet
        self.slack = slack
        self.facetime = facetime
        self.zoom = zoom
        self.discord = discord
        self.telegram = telegram
        self.whatsapp = whatsapp
        self.teams = teams
        self.systemMic = systemMic
        self.calendar = calendar
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        meet = try container.decodeIfPresent(Bool.self, forKey: .meet) ?? true
        slack = try container.decodeIfPresent(Bool.self, forKey: .slack) ?? true
        facetime = try container.decodeIfPresent(Bool.self, forKey: .facetime) ?? true
        zoom = try container.decodeIfPresent(Bool.self, forKey: .zoom) ?? true
        discord = try container.decodeIfPresent(Bool.self, forKey: .discord) ?? true
        telegram = try container.decodeIfPresent(Bool.self, forKey: .telegram) ?? true
        whatsapp = try container.decodeIfPresent(Bool.self, forKey: .whatsapp) ?? true
        teams = try container.decodeIfPresent(Bool.self, forKey: .teams) ?? true
        systemMic = try container.decodeIfPresent(Bool.self, forKey: .systemMic) ?? true
        calendar = try container.decodeIfPresent(Bool.self, forKey: .calendar) ?? true
    }
}

struct SettingsState: Codable {
    var sources: SourceToggles
    var calendarLookaheadMinutes: Int
    var browserApp: String
    var defaultCallApp: String
    var previewKeyStates: Bool
    var previewScene: String

    init(
        sources: SourceToggles,
        calendarLookaheadMinutes: Int,
        browserApp: String,
        defaultCallApp: String,
        previewKeyStates: Bool,
        previewScene: String
    ) {
        self.sources = sources
        self.calendarLookaheadMinutes = calendarLookaheadMinutes
        self.browserApp = browserApp
        self.defaultCallApp = defaultCallApp
        self.previewKeyStates = previewKeyStates
        self.previewScene = previewScene
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sources = try container.decodeIfPresent(SourceToggles.self, forKey: .sources) ?? .allEnabled
        calendarLookaheadMinutes = try container.decodeIfPresent(Int.self, forKey: .calendarLookaheadMinutes) ?? 15
        browserApp = try container.decodeIfPresent(String.self, forKey: .browserApp) ?? "Dia"
        defaultCallApp = try container.decodeIfPresent(String.self, forKey: .defaultCallApp) ?? "meet"
        previewKeyStates = try container.decodeIfPresent(Bool.self, forKey: .previewKeyStates) ?? false
        previewScene = try container.decodeIfPresent(String.self, forKey: .previewScene) ?? "idle"
    }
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

enum DefaultCallApp: String, CaseIterable, Identifiable {
    case meet
    case zoom
    case facetime
    case slack
    case discord
    case teams
    case whatsapp
    case telegram

    var id: String { rawValue }

    var title: String {
        switch self {
        case .meet: return "Google Meet"
        case .zoom: return "Zoom"
        case .facetime: return "FaceTime"
        case .slack: return "Slack"
        case .discord: return "Discord"
        case .teams: return "Microsoft Teams"
        case .whatsapp: return "WhatsApp"
        case .telegram: return "Telegram"
        }
    }
}

enum PreviewScene: String, CaseIterable, Identifiable {
    case idle
    case idleSystemMuted = "idle-system-muted"
    case meetLive = "meet-live"
    case meetMuted = "meet-muted"
    case incomingFaceTime = "incoming-facetime"
    case incomingSlack = "incoming-slack"
    case incomingZoom = "incoming-zoom"
    case faceTimeLive = "facetime-live"
    case slackLive = "slack-live"
    case zoomLive = "zoom-live"
    case discordLive = "discord-live"
    case teamsLive = "teams-live"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .idle: return "Idle"
        case .idleSystemMuted: return "System muted"
        case .meetLive: return "Meet live"
        case .meetMuted: return "Meet muted"
        case .incomingFaceTime: return "Incoming FaceTime"
        case .incomingSlack: return "Incoming Slack"
        case .incomingZoom: return "Incoming Zoom"
        case .faceTimeLive: return "FaceTime live"
        case .slackLive: return "Slack live"
        case .zoomLive: return "Zoom live"
        case .discordLive: return "Discord live"
        case .teamsLive: return "Teams live"
        }
    }
}
