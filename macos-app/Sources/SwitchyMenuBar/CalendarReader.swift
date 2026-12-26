import EventKit

/// Reads upcoming events with the normal macOS Calendar permission. The daemon picks the meeting to join.
@MainActor
final class CalendarReader {
    enum Access { case notAsked, allowed, denied }

    /// The shape of `CalendarEventRow` in the protocol package.
    struct Event: Encodable {
        var id: String
        var title: String
        var startMs: Double
        var endMs: Double
        var allDay: Bool
        var cancelled: Bool
        var declined: Bool
        var calendar: String
        var location: String
        var notes: String
        var url: String
        var conferenceUrl = ""
    }

    private struct Feed: Encodable {
        var allowed: Bool
        var events: [Event]
    }

    private lazy var store = EKEventStore()

    var access: Access {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: return .allowed
        case .notDetermined: return .notAsked
        default: return .denied
        }
    }

    func ask() async {
        _ = try? await store.requestFullAccessToEvents()
    }

    func feed(now: Date = Date()) -> String? {
        let events = access == .allowed ? read(from: now) : []
        guard let data = try? JSONEncoder().encode(Feed(allowed: access == .allowed, events: events)) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Meetings already running count too. A day ahead keeps Join working for a while after the app quits.
    private func read(from now: Date) -> [Event] {
        let range = store.predicateForEvents(
            withStart: now.addingTimeInterval(-12 * 3600), end: now.addingTimeInterval(24 * 3600), calendars: nil
        )
        return store.events(matching: range).filter { $0.calendar?.type != .birthday }.map { event in
            Event(
                id: event.eventIdentifier ?? UUID().uuidString,
                title: event.title ?? "",
                startMs: (event.startDate.timeIntervalSince1970 * 1000).rounded(),
                endMs: (event.endDate.timeIntervalSince1970 * 1000).rounded(),
                allDay: event.isAllDay,
                cancelled: event.status == .canceled,
                declined: event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false,
                calendar: event.calendar?.title ?? "",
                location: event.location ?? "",
                notes: event.notes ?? "",
                url: event.url?.absoluteString ?? ""
            )
        }
    }
}
