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

    /// The shape `updateSettings` expects.
    var payload: [String: Bool] {
        [
            "meet": meet, "slack": slack, "facetime": facetime, "zoom": zoom, "discord": discord,
            "telegram": telegram, "whatsapp": whatsapp, "teams": teams, "systemMic": systemMic, "calendar": calendar,
        ]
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
    var callStartBanner: Bool

    init(
        sources: SourceToggles,
        calendarLookaheadMinutes: Int,
        browserApp: String,
        defaultCallApp: String,
        previewKeyStates: Bool,
        previewScene: String,
        callStartBanner: Bool = true
    ) {
        self.sources = sources
        self.calendarLookaheadMinutes = calendarLookaheadMinutes
        self.browserApp = browserApp
        self.defaultCallApp = defaultCallApp
        self.previewKeyStates = previewKeyStates
        self.previewScene = previewScene
        self.callStartBanner = callStartBanner
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sources = try container.decodeIfPresent(SourceToggles.self, forKey: .sources) ?? .allEnabled
        calendarLookaheadMinutes = try container.decodeIfPresent(Int.self, forKey: .calendarLookaheadMinutes) ?? 15
        browserApp = try container.decodeIfPresent(String.self, forKey: .browserApp) ?? "Dia"
        defaultCallApp = try container.decodeIfPresent(String.self, forKey: .defaultCallApp) ?? "meet"
        previewKeyStates = try container.decodeIfPresent(Bool.self, forKey: .previewKeyStates) ?? false
        previewScene = try container.decodeIfPresent(String.self, forKey: .previewScene) ?? "idle"
        callStartBanner = try container.decodeIfPresent(Bool.self, forKey: .callStartBanner) ?? true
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

struct DetectedState: Codable {
    struct App: Codable {
        var app: String
        var status: String
    }

    struct Tab: Codable {
        var tabId: Int
        var app: String
        var title: String
        var status: String
    }

    var apps: [App]
    var tabs: [Tab]
}

struct Snapshot: Codable {
    var status: String
    var source: String
    var appLabel: String
    var durationMs: Double?
    var startedAt: Double?
    var incoming: IncomingState?
    var via: String?
    var callLocation: String?
    var callTitle: String?
    var callEndsAt: Double?
    var micMuted: Bool
    var cameraOff: Bool
    var cameraAvailable: Bool
    var micMode: String
    var smartCall: String
    var keys: KeyStates
    var health: HealthState
    var settings: SettingsState
    var nextMeeting: MeetingState?
    /// Missing when the background service is older than the app.
    var detected: DetectedState?
    var preview: Bool
    var updatedAt: Double
}

struct SnapshotEnvelope: Codable {
    var type: String
    var snapshot: Snapshot?
    var ok: Bool?
    var error: String?
}

/// The eight call apps, in the order the design lists them.
enum CallApp: String, CaseIterable, Identifiable {
    case meet
    case zoom
    case teams
    case slack
    case facetime
    case discord
    case telegram
    case whatsapp

    var id: String { rawValue }

    var title: String {
        switch self {
        case .meet: return "Google Meet"
        case .zoom: return "Zoom"
        case .teams: return "Microsoft Teams"
        case .slack: return "Slack"
        case .facetime: return "FaceTime"
        case .discord: return "Discord"
        case .telegram: return "Telegram"
        case .whatsapp: return "WhatsApp"
        }
    }

    /// How a call in this app is named in the status pill.
    var callTitle: String { self == .slack ? "Slack huddle" : title }

    /// The name on the call tile, where space is short.
    var tileTitle: String { self == .teams ? "Teams" : callTitle }

    var sourceTitle: String { self == .slack ? "Slack huddles" : title }

    var sourceNote: String? {
        switch self {
        case .meet: return "Web"
        case .zoom, .teams: return "Desktop and web"
        case .facetime: return "and iPhone calls"
        default: return nil
        }
    }

    var leaveNoun: String {
        switch self {
        case .meet, .zoom, .teams: return "meeting"
        case .slack: return "huddle"
        default: return "call"
        }
    }

    var source: WritableKeyPath<SourceToggles, Bool> {
        switch self {
        case .meet: return \.meet
        case .zoom: return \.zoom
        case .teams: return \.teams
        case .slack: return \.slack
        case .facetime: return \.facetime
        case .discord: return \.discord
        case .telegram: return \.telegram
        case .whatsapp: return \.whatsapp
        }
    }

    /// Google Meet has no Mac app, so it always uses the drawn logo.
    var bundleIdentifiers: [String] {
        switch self {
        case .meet: return []
        case .zoom: return ["us.zoom.xos"]
        case .teams: return ["com.microsoft.teams2", "com.microsoft.teams"]
        case .slack: return ["com.tinyspeck.slackmacgap"]
        case .facetime: return ["com.apple.FaceTime"]
        case .discord: return ["com.hnc.Discord"]
        case .telegram: return ["ru.keepcoder.Telegram", "com.tdesktop.Telegram", "org.telegram.desktop"]
        case .whatsapp: return ["net.whatsapp.WhatsApp", "WhatsApp"]
        }
    }
}
