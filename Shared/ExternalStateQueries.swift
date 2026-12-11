import Foundation
import AppIntents
import WidgetKit
import UserNotifications

struct RefreshConfiguration: Codable, Sendable {
    var externalQueries = false
    var zeroIsSilent: Bool? = nil
    var changed: Double = 0
}

@MainActor enum RefreshPreferences {
    static let prefix = "clearcontrol.refresh.config."
    static let title = "ClearControl configuración"
    private static let key = "clearcontrol.refresh.config.v1"
    static var saved: RefreshConfiguration {
        guard let bytes = UserDefaults.standard.data(forKey: key),
              let value = try? JSONDecoder().decode(RefreshConfiguration.self, from: bytes) else { return .init() }
        return value
    }
    private static func matches(_ list: [UNNotification]) -> [UNNotification] {
        list.filter { $0.request.identifier.hasPrefix(prefix) && $0.request.content.title == title }
    }
    static func consume(_ list: [UNNotification], remove: Bool) {
        let events = matches(list)
        let candidates = events.compactMap { event -> RefreshConfiguration? in
            guard let data = event.request.content.userInfo["config"] as? Data, data.count < 1000 else { return nil }
            return try? JSONDecoder().decode(RefreshConfiguration.self, from: data)
        }
        if let latest = candidates.max(by: { $0.changed < $1.changed }),
           latest.changed >= saved.changed, let data = try? JSONEncoder().encode(latest) {
            UserDefaults.standard.set(data, forKey: key)
        }
        if remove && !events.isEmpty {
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: events.map { $0.request.identifier })
        }
    }
    static func publish(_ configuration: RefreshConfiguration) async throws {
        let center = UNUserNotificationCenter.current()
        let authorization = await center.notificationSettings().authorizationStatus
        guard authorization == .authorized || authorization == .provisional else { throw BridgeError.permission }
        var config = configuration
        config.changed = Date().timeIntervalSince1970
        let bytes = try JSONEncoder().encode(config)
        let old = matches(await center.deliveredNotifications()).map { $0.request.identifier }
        let id = prefix + UUID().uuidString.lowercased()
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = "Configuración de actualización"
        content.userInfo = ["config": bytes]
        content.sound = nil
        content.interruptionLevel = .passive
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        UserDefaults.standard.set(bytes, forKey: key)
        if !old.isEmpty { center.removeDeliveredNotifications(withIdentifiers: old) }
        for _ in 0..<5 {
            if (await center.deliveredNotifications()).contains(where: { $0.request.identifier == id }) { break }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        ControlCenter.shared.reloadAllControls()
    }
}

// Optional shared automation for externally observed settings.
// The default is disabled, and no external app is downloaded or launched.
@MainActor enum ExternalStateQueries {
    static let prefix = "clearcontrol.external."
    static let token = "actualizar_estados"
    static func request(_ report: StateReport) async throws {
        let center = UNUserNotificationCenter.current()
        let uuid = UUID().uuidString.lowercased()
        let id = prefix + uuid
        let content = UNMutableNotificationContent()
        content.title = "ClearControl"
        content.body = token
        content.subtitle = uuid
        content.userInfo = ["report": try JSONEncoder().encode(report)]
        content.sound = nil
        content.interruptionLevel = .timeSensitive
        // Remove only abandoned old requests, never an active callback.
        let stale = (await center.deliveredNotifications()).filter {
            $0.request.identifier.hasPrefix(prefix) && Date().timeIntervalSince($0.date) > 60
        }.map { $0.request.identifier }
        center.removeDeliveredNotifications(withIdentifiers: stale)
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        var wasDelivered = false
        // The local state update was already published. Keep the trigger alive
        // while the optional read-only Shortcut gathers its own values.
        for _ in 0..<32 {
            try await Task.sleep(nanoseconds: 250_000_000)
            let present = (await center.deliveredNotifications()).contains { $0.request.identifier == id }
            if wasDelivered && !present { return }
            wasDelivered = wasDelivered || present
        }
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
    static func accept(requestID: String, cellular: Bool?, vpn: Bool?, dnd: Bool?, dark: Bool?) async throws {
        guard UUID(uuidString: requestID) != nil else { throw BridgeError.invalidIdentifier }
        let id = prefix + requestID.lowercased()
        let center = UNUserNotificationCenter.current()
        guard let event = (await center.deliveredNotifications()).first(where: {
            $0.request.identifier == id && $0.request.content.title == "ClearControl" && $0.request.content.body == token
        }), Date().timeIntervalSince(event.date) < 60,
        let bytes = event.request.content.userInfo["report"] as? Data,
        let original = try? JSONDecoder().decode(StateReport.self, from: bytes) else {
            throw ExternalObservationError.expired
        }
        if let last = GlobalStateStore.latest, last.started > original.started {
            center.removeDeliveredNotifications(withIdentifiers: [id])
            throw ExternalObservationError.expired
        }
        let provided: [String: Bool] = ["datos": cellular, "vpn": vpn, "no_molestar": dnd, "oscuro": dark].compactMapValues { $0 }
        guard !provided.isEmpty else { throw ExternalObservationError.empty }
        let updated = original.observations.map { row -> StateObservation in
            guard let value = provided[row.id] else { return row }
            return .init(id: row.id, value: value, verified: true, source: "Atajos", detail: "Valor devuelto por la automatización de lectura configurada por el usuario.")
        }
        try await GlobalStateStore.publish(.init(started: original.started, observations: updated, origin: "consulta local + Atajos"))
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
}
enum ExternalObservationError: LocalizedError {
    case expired, empty
    var errorDescription: String? {
        switch self {
        case .expired: return "No hay una solicitud de actualización vigente con ese identificador."
        case .empty: return "No se proporcionaron lecturas. Dejá sin valor las que no se puedan consultar."
        }
    }
}
struct RecordExternalStatesIntent: AppIntent {
    static let title: LocalizedStringResource = "Registrar estados consultados ClearControl"
    static let description = IntentDescription("Devuelve exclusivamente lecturas reales de la automatización actualizar_estados. Dejá vacíos los ajustes sin lectura.")
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Identificador (subtítulo)") var requestID: String
    @Parameter(title: "Datos móviles") var cellular: Bool?
    @Parameter(title: "VPN del usuario (no LocalDevVPN)") var vpn: Bool?
    @Parameter(title: "No molestar") var dnd: Bool?
    @Parameter(title: "Apariencia oscura actual") var dark: Bool?
    static var parameterSummary: some ParameterSummary {
        Summary("Registrar estados \(\.$requestID): datos \(\.$cellular), VPN \(\.$vpn), No molestar \(\.$dnd), apariencia oscura \(\.$dark)")
    }
    @MainActor func perform() async throws -> some IntentResult {
        try await ExternalStateQueries.accept(requestID: requestID, cellular: cellular, vpn: vpn, dnd: dnd, dark: dark)
        return .result()
    }
}

// Personal automations for the specific No molestar Focus call this intent
// when it turns on and off, including changes made outside Grimoire.
struct RecordDoNotDisturbChange: AppIntent {
    static let title: LocalizedStringResource = "Registrar cambio de No molestar en Grimoire"
    static var openAppWhenRun: Bool = false
    @Parameter(title: "No molestar activado") var active: Bool

    @MainActor func perform() async throws -> some IntentResult {
        try await FocusChangeBridge.publish(active)
        return .result()
    }
}

@MainActor enum FocusChangeBridge {
    private static let prefix = "clearcontrol.focus.observed."
    private static let control = "no_molestar"

    nonisolated static func isObservation(_ request: UNNotificationRequest) -> Bool {
        request.identifier.hasPrefix("clearcontrol.focus.observed.") && request.content.title == "Grimoire" &&
        UUID(uuidString: String(request.identifier.dropFirst("clearcontrol.focus.observed.".count))) != nil &&
        request.content.userInfo["active"] is Bool && request.content.userInfo["time"] is Double
    }

    static func publish(_ active: Bool) async throws {
        let now = Date().timeIntervalSince1970
        let center = UNUserNotificationCenter.current()
        let authorization = await center.notificationSettings().authorizationStatus
        guard authorization == .authorized || authorization == .provisional else { throw BridgeError.permission }
        let content = UNMutableNotificationContent()
        content.title = "Grimoire"
        content.body = active ? "No molestar activado" : "No molestar desactivado"
        content.interruptionLevel = .passive
        content.userInfo = ["active": active, "time": now]
        // Remove only events already visible before this write. Concurrent
        // publications stay ordered by observation time in the widget.
        let old = await center.deliveredNotifications().filter {
            isObservation($0.request) &&
            ($0.request.content.userInfo["time"] as? Double ?? .infinity) < now
        }.map { $0.request.identifier }
        let id = prefix + UUID().uuidString
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        GlobalStateStore.recordObservation(control, value: active, started: now)
        if !old.isEmpty { center.removeDeliveredNotifications(withIdentifiers: old) }
        for _ in 0..<5 {
            if (await center.deliveredNotifications()).contains(where: { $0.request.identifier == id }) { break }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        ControlCenter.shared.reloadControls(ofKind: ControlSpec.spec(control).kind)
    }

    static func consume(_ delivered: [UNNotification]) {
        let changes = delivered.filter { isObservation($0.request) }
        guard !changes.isEmpty else { return }
        for change in changes {
            let info = change.request.content.userInfo
            if let value = info["active"] as? Bool, let time = info["time"] as? Double,
               time > 0, time <= Date().timeIntervalSince1970 + 1 {
                GlobalStateStore.recordObservation(control, value: value, started: time)
            }
        }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: changes.map { $0.request.identifier })
    }
}
