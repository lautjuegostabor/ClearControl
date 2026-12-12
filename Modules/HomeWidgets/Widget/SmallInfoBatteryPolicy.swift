import Foundation

enum SmallInfoBatteryState: String {
    case normal, charging, saving, critical, unknown
}

enum SmallInfoBatteryPolicy {
    static func level(_ raw: Float) -> Int? {
        guard raw.isFinite, (0...1).contains(raw) else { return nil }
        return Int((raw * 100).rounded())
    }
    static func state(level: Int?, plugged: Bool?, lowPower: Bool) -> SmallInfoBatteryState {
        if plugged == true { return .charging }
        if lowPower { return .saving }
        if let level, level <= 10 { return .critical }
        if plugged == false { return .normal }
        return .unknown
    }
}

// Explicit charger automations execute directly in the widget extension,
// so the existing local container is enough; no cross-app sharing or extra entitlement.
struct SmallInfoBatteryEvent: Codable, Equatable {
    let connected: Bool
    let at: Date
}
enum SmallInfoBatteryEventStore {
    private static let key = "grimoire.widgets.hello.charger.v1"
    static func read(defaults: UserDefaults = .standard) -> SmallInfoBatteryEvent? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(SmallInfoBatteryEvent.self, from: data)
    }
    static func save(_ event: SmallInfoBatteryEvent, defaults: UserDefaults = .standard) throws {
        defaults.set(try JSONEncoder().encode(event), forKey: key)
        guard read(defaults: defaults) == event else { throw CocoaError(.fileWriteUnknown) }
    }
    static let kinds = ["GrimoireWidgetSmallInfoColor", "GrimoireWidgetSmallInfoGlass", "GrimoireWidgetSmallInfoCrystal", "GrimoireWidgetSmallInfoPastel", "GrimoireWidgetSmallInfoUnified"]
}
extension SmallInfoBatteryPolicy {
    static func recentEvent(_ event: SmallInfoBatteryEvent?, at now: Date, maxAge: TimeInterval) -> Bool {
        guard let event else { return false }
        return (0...maxAge).contains(now.timeIntervalSince(event.at))
    }
    static func resolve(native: Bool?, event: SmallInfoBatteryEvent?, at now: Date) -> Bool? {
        // Prefer the live system read. Charger events are an optional
        // short-lived fallback only when UIKit cannot report a state.
        if let native { return native }
        if let event, recentEvent(event, at: now, maxAge: 120) { return event.connected }
        return nil
    }
}
