import Foundation
import AppIntents
import UserNotifications
import WidgetKit

// Existing notification body tokens remain unchanged.
enum ConnectivitySetting: String, CaseIterable {
    case wifi, datos, bluetooth, avion, linterna, orientacion, hotspot, ahorro_on, ahorro_off
    var controlKind: String {
        switch self {
        case .wifi: return "com.clearcontrol.app.wifi"
        case .datos: return "com.clearcontrol.app.data"
        case .ahorro_on, .ahorro_off: return "com.clearcontrol.app.ahorro"
        default: return "com.clearcontrol.app." + rawValue
        }
    }
}

struct ConnectivityIntent: AppIntent {
    static let title: LocalizedStringResource = "Solicitar cambio de conectividad"
    static var isDiscoverable = false
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Ajuste") var setting: String
    init() {}
    init(setting: String) { self.setting = setting }

    @MainActor
    func perform() async throws -> some IntentResult {
        try await ConnectivityBridge.send(setting)
        return .result()
    }
}

// The value comes from iOS, not from a saved or optimistically flipped bit.
struct LowPowerIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Cambiar ahorro de batería"
    static var isDiscoverable = false
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Activado") var value: Bool
    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        try await ConnectivityBridge.send(value ? "ahorro_on" : "ahorro_off")
        return .result()
    }
}

// Optional last action in a Shortcut. It removes only completed requests for
// the selected token; the default delayed cleanup needs no automation edits.
struct CompleteConnectivityIntent: AppIntent {
    static let title: LocalizedStringResource = "Finalizar solicitud ClearControl"
    static let description = IntentDescription("Elimina las notificaciones de la solicitud y actualiza el control.")
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Código del ajuste") var setting: String
    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let adjustment = ConnectivitySetting(rawValue: setting) else {
            throw BridgeError.invalidSetting
        }
        // Remove only the oldest matching delivered request; newer requests may
        // be awaiting their own automation.
        let center = UNUserNotificationCenter.current()
        let delivered = await center.deliveredNotifications()
        if let completed = delivered.filter({
            $0.request.content.title == "ClearControl" &&
            $0.request.content.body == setting
        }).min(by: { $0.date < $1.date }) {
            center.removeDeliveredNotifications(withIdentifiers: [completed.request.identifier])
        }
        ControlCenter.shared.reloadControls(ofKind: adjustment.controlKind)
        return .result()
    }
}

enum ConnectivityBridge {
    static let cleanupDelay: UInt64 = 3_000_000_000
    static let staleAge: TimeInterval = 30

    @MainActor
    static func send(_ setting: String) async throws {
        guard let adjustment = ConnectivitySetting(rawValue: setting) else { throw BridgeError.invalidSetting }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { throw BridgeError.permission }

        // Recover missed cleanup from earlier runs, without touching recent requests.
        let delivered = await center.deliveredNotifications()
        let stale = delivered.filter {
            $0.request.content.title == "ClearControl" &&
            ConnectivitySetting(rawValue: $0.request.content.body) != nil &&
            Date().timeIntervalSince($0.date) > staleAge
        }.map { $0.request.identifier }
        if !stale.isEmpty { center.removeDeliveredNotifications(withIdentifiers: stale) }

        let content = UNMutableNotificationContent()
        content.title = "ClearControl"
        content.body = setting
        content.sound = nil
        content.interruptionLevel = .timeSensitive
        let identifier = UUID().uuidString
        try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))

        // Keep the intent alive while the automation receives the event.
        // Never remove pending requests or notifications belonging to other presses.
        // This is a grace period, not an execution acknowledgement.
        try await Task.sleep(nanoseconds: cleanupDelay)
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
        ControlCenter.shared.reloadControls(ofKind: adjustment.controlKind)
    }

    @MainActor
    static func clearDeliveredRequests() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.deliveredNotifications().filter {
            $0.request.content.title == "ClearControl" &&
            ConnectivitySetting(rawValue: $0.request.content.body) != nil
        }.map { $0.request.identifier }
        if !ids.isEmpty { center.removeDeliveredNotifications(withIdentifiers: ids) }
    }
}

enum BridgeError: LocalizedError {
    case invalidSetting, permission
    var errorDescription: String? {
        switch self {
        case .invalidSetting: return "Ajuste desconocido."
        case .permission: return "Abrí ClearControl y autorizá las notificaciones."
        }
    }
}
