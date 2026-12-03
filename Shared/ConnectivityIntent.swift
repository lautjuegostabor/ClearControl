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

// Run as the final action of the notification automation. The subtitle is
// an exact correlation ID, never inferred from arrival order.
struct CompleteConnectivityIntent: AppIntent {
    static let title: LocalizedStringResource = "Finalizar solicitud ClearControl"
    static let description = IntentDescription("Elimina el aviso exacto de la automatización completada y actualiza el control.")
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Código del ajuste") var setting: String
    @Parameter(title: "Identificador (subtítulo)") var requestID: String
    static var parameterSummary: some ParameterSummary {
        Summary("Finalizar \(\.$setting) con identificador \(\.$requestID)")
    }
    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let adjustment = ConnectivitySetting(rawValue: setting) else { throw BridgeError.invalidSetting }
        guard UUID(uuidString: requestID) != nil else { throw BridgeError.invalidIdentifier }
        let identifier = "clearcontrol." + requestID.lowercased()
        let center = UNUserNotificationCenter.current()
        let delivered = await center.deliveredNotifications()
        if delivered.contains(where: {
            $0.request.identifier == identifier &&
            $0.request.content.title == "ClearControl" &&
            $0.request.content.subtitle == requestID &&
            $0.request.content.body == setting
        }) {
            center.removeDeliveredNotifications(withIdentifiers: [identifier])
        }
        ControlCenter.shared.reloadControls(ofKind: adjustment.controlKind)
        return .result()
    }
}

enum ConnectivityBridge {
    static let staleAge: TimeInterval = 60

    @MainActor
    static func send(_ setting: String) async throws {
        guard ConnectivitySetting(rawValue: setting) != nil else { throw BridgeError.invalidSetting }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { throw BridgeError.permission }
        // Clean abandoned old requests, never other notifications or a recent press.
        let delivered = await center.deliveredNotifications()
        let stale = delivered.filter {
            $0.request.content.title == "ClearControl" &&
            ConnectivitySetting(rawValue: $0.request.content.body) != nil &&
            Date().timeIntervalSince($0.date) > staleAge
        }.map { $0.request.identifier }
        if !stale.isEmpty { center.removeDeliveredNotifications(withIdentifiers: stale) }

        let token = UUID().uuidString.lowercased()
        let content = UNMutableNotificationContent()
        content.title = "ClearControl"
        content.body = setting
        content.subtitle = token
        content.sound = nil
        // Preserve the delivery mode already demonstrated on the user's device.
        content.interruptionLevel = .timeSensitive
        try await center.add(UNNotificationRequest(identifier: "clearcontrol." + token, content: content, trigger: nil))
        // No artificial delay: completion and reload are driven by the callback.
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
    case invalidSetting, invalidIdentifier, permission
    var errorDescription: String? {
        switch self {
        case .invalidSetting: return "Ajuste desconocido."
        case .invalidIdentifier: return "El identificador debe ser el subtítulo de la notificación."
        case .permission: return "Abrí ClearControl y autorizá las notificaciones."
        }
    }
}
