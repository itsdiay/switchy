import Foundation

/// Tells a call that has just started from one that was already on.
struct CallStart {
    enum Change: Equatable {
        case started(answered: Bool)
        case ended
    }

    private struct Call: Equatable {
        var app: String
        var via: String?
        var web: Bool

        /// Whether the helper that reports this call is connected. Without it the call only looks over.
        func canBeSeen(in snapshot: Snapshot) -> Bool {
            web ? snapshot.health.extensionConnected : snapshot.health.accessibility
        }
    }

    /// Calls reported this soon after the first snapshot were on before Switchy opened.
    private static let opening: TimeInterval = 5
    /// The same app's call can drop out for a moment and come back.
    private static let blink: TimeInterval = 3
    /// After its helper reconnects, a call takes longer to be reported again.
    private static let reconnect: TimeInterval = 10
    private static let answering: TimeInterval = 5

    private var firstSnapshot: Date?
    private var current: Call?
    private var last: (call: Call, returnsBefore: Date, seen: Bool)?
    private var rang: (app: String, at: Date)?

    mutating func update(_ snapshot: Snapshot, now: Date) -> Change? {
        // A key test hides the real state, so it says nothing about calls.
        guard !snapshot.preview else { return nil }
        let firstSnapshot = self.firstSnapshot ?? now
        self.firstSnapshot = firstSnapshot

        switch snapshot.status {
        case "incoming":
            // A call that is already on goes on while another one rings.
            rang = (snapshot.source, now)
            return nil
        case "in-call":
            let call = Call(app: snapshot.source, via: snapshot.via, web: snapshot.callLocation == "web")
            let answered = rang.map { $0.app == call.app && now.timeIntervalSince($0.at) < Self.answering } ?? false
            let returned = last.map { $0.call == call && now < $0.returnsBefore } ?? false
            let same = call == current
            current = call
            last = nil
            rang = nil
            if same || !answered && (returned || now.timeIntervalSince(firstSnapshot) < Self.opening) { return nil }
            return .started(answered: answered)
        default:
            if let call = current {
                current = nil
                let seen = call.canBeSeen(in: snapshot)
                last = (call, seen ? now.addingTimeInterval(Self.blink) : .distantFuture, seen)
                return .ended
            }
            if let last, !last.seen, last.call.canBeSeen(in: snapshot) {
                self.last = (last.call, now.addingTimeInterval(Self.reconnect), true)
            }
            return nil
        }
    }
}

/// What the call start banner says.
struct CallBannerState: Equatable {
    var app: CallApp
    var title: String
    var detail: String
    var micMuted: Bool
    /// Missing on calls without a camera.
    var cameraOff: Bool?

    /// Nothing unless a real call is on.
    init?(_ snapshot: Snapshot, answered: Bool) {
        guard snapshot.status == "in-call", !snapshot.preview, let app = CallApp(rawValue: snapshot.source) else { return nil }
        self.app = app
        title = snapshot.callTitle.flatMap { $0.isEmpty ? nil : $0 } ?? (snapshot.via == "iphone" ? "iPhone call" : app.callTitle)
        detail = answered ? "Answering" : "Joining"
        micMuted = snapshot.keys.mic != "unmuted"
        cameraOff = snapshot.keys.camera == "idle" ? nil : snapshot.keys.camera == "off"
    }

    var spoken: String {
        let camera = cameraOff.map { $0 ? ", camera off" : ", camera on" } ?? ""
        return "\(detail) \(title). \(micMuted ? "Muted" : "Mic on")\(camera)."
    }
}
