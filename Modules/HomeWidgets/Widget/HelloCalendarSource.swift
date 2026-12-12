import Foundation
import EventKit

actor HelloCalendarSource {
    static let shared = HelloCalendarSource()
    private let store = EKEventStore()
    func read(at now: Date) -> HelloEventReading {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return .permission }
        store.reset()
        // Include every available calendar (subscribed holidays, birthdays,
        // work, personal, etc.). Do not filter by source or calendar type.
        let calendars = store.calendars(for: .event)
        guard !calendars.isEmpty else { return .empty }
        let calendar = Calendar.autoupdatingCurrent
        guard let limit = calendar.date(byAdding: .day, value: 2, to: calendar.startOfDay(for: now)) else { return .unavailable }
        let predicate = store.predicateForEvents(withStart: calendar.startOfDay(for: now), end: limit, calendars: calendars)
        let items = store.events(matching: predicate).compactMap { event -> HelloCalendarEvent? in
            guard event.status != .canceled, let start = event.startDate, let end = event.endDate,
                  start < limit, end > now else { return nil }
            let clean = (event.title ?? "").split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            return HelloCalendarEvent(title: clean.isEmpty ? "Evento" : clean, start: start, allDay: event.isAllDay, end: end)
        }
        return HelloEventPolicy.next(items, at: now, calendar: calendar)
    }
}
