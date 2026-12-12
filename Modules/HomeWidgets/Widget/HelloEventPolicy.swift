import Foundation

struct HelloCalendarEvent: Equatable, Sendable {
    let title: String
    let start: Date
    let allDay: Bool
    var end: Date? = nil
}
enum HelloEventReading: Equatable, Sendable {
    case permission, unavailable, empty, event(HelloCalendarEvent)
    static let preview = Self.event(.init(title: "Reunión", start: Date().addingTimeInterval(3600), allDay: false))
    var asset: String? {
        switch self {
        case .empty: return "SmallInfoEventPlus"
        case .event: return "SmallInfoEventOne"
        case .permission, .unavailable: return nil
        }
    }
    func text(at now: Date, calendar: Calendar = .autoupdatingCurrent) -> String {
        switch self {
        case .permission: return "Permití Calendario\nen GrimoireWidget"
        case .unavailable: return "Calendario\nno disponible"
        case .empty: return "No hay eventos para\nel día de hoy"
        case .event(let event):
            let f = DateFormatter()
            f.locale = Locale(identifier: "es_AR")
            f.calendar = calendar; f.timeZone = calendar.timeZone
            let day: String
            if calendar.isDate(event.start, inSameDayAs: now) || (event.start < now && (event.end.map { $0 > now } ?? false)) { day = "Hoy" }
            else if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(event.start, inSameDayAs: tomorrow) { day = "Mañana" }
            else { f.dateFormat = "EEE d MMM"; day = f.string(from: event.start) }
            f.dateFormat = "HH:mm"
            let stamp = event.allDay ? day + " · Todo el día" : day + ", " + f.string(from: event.start)
            return stamp + "\n" + event.title
        }
    }
}
enum HelloEventPolicy {
    static func next(_ events: [HelloCalendarEvent], at now: Date, calendar: Calendar = .autoupdatingCurrent) -> HelloEventReading {
        guard let limit = calendar.date(byAdding: .day, value: 2, to: calendar.startOfDay(for: now)) else { return .unavailable }
        let eligible = events.filter { item in
            item.start < limit && (item.start >= now || (item.end.map { $0 > now } ?? false))
        }
        guard let next = eligible.min(by: {
            $0.start == $1.start ? $0.title < $1.title : $0.start < $1.start
        }) else { return .empty }
        return .event(next)
    }
    static func refresh(at now: Date, event: HelloEventReading, weather: Date, calendar: Calendar = .autoupdatingCurrent) -> Date {
        var next = min(now.addingTimeInterval(900), weather)
        if let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) { next = min(next, midnight) }
        if case .event(let item) = event {
            if item.start > now { next = min(next, item.start) }
            if let end = item.end, end > now { next = min(next, end) }
        }
        return max(now.addingTimeInterval(1), next)
    }
    static let kinds = ["GrimoireWidgetSmallInfoColor","GrimoireWidgetSmallInfoGlass","GrimoireWidgetSmallInfoCrystal","GrimoireWidgetSmallInfoPastel","GrimoireWidgetSmallInfoUnified"]
}
