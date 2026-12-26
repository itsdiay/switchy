import EventKit
import Foundation

/// Reads Calendar through EventKit inside Switchy.app and writes a cache file
/// that the local daemon reads first, so Join Meeting works without Full Disk Access.
@MainActor
final class CalendarSync {
    static let shared = CalendarSync()

    private let store = EKEventStore()
    private var timer: Timer?
    private var observer: NSObjectProtocol?

    static var cacheURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Switchy/calendar-events.json")
    }

    var authorized: Bool {
        let status = EKEventStore.authorizationStatus(for: .event)
        if status == .fullAccess { return true }
        return status == .authorized
    }

    var denied: Bool {
        let status = EKEventStore.authorizationStatus(for: .event)
        return status == .denied || status == .restricted || status == .writeOnly
    }

    func start() {
        guard timer == nil else { return }
        observer = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.sync() }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.sync() }
        }
        sync()
    }

    func requestAccess(completion: @escaping @MainActor (Bool) -> Void) {
        store.requestFullAccessToEvents { [weak self] granted, _ in
            Task { @MainActor in
                self?.sync()
                completion(granted)
            }
        }
    }

    func sync() {
        let payload: [String: Any] = [
            "version": 1,
            "source": "eventkit",
            "updatedAt": Date().timeIntervalSince1970 * 1000,
            "authorized": authorized,
            "events": authorized ? readEvents() : [],
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]) else { return }
        let url = Self.cacheURL
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    private func readEvents() -> [[String: Any]] {
        let now = Date()
        let start = now.addingTimeInterval(-12 * 60 * 60)
        let end = now.addingTimeInterval(24 * 60 * 60)
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate).map { event in
            let declined = event.attendees?.contains {
                $0.isCurrentUser && $0.participantStatus == .declined
            } ?? false
            return [
                "id": event.eventIdentifier ?? event.calendarItemIdentifier,
                "title": event.title ?? "",
                "startMs": (event.startDate ?? now).timeIntervalSince1970 * 1000,
                "endMs": (event.endDate ?? event.startDate ?? now).timeIntervalSince1970 * 1000,
                "allDay": event.isAllDay,
                "cancelled": event.status == .canceled,
                "declined": declined,
                "calendar": event.calendar?.title ?? "",
                "location": event.location ?? "",
                "notes": event.notes ?? "",
                "url": event.url?.absoluteString ?? "",
                "conferenceUrl": "",
            ]
        }
    }
}
