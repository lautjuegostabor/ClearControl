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
        // The UUID identifies this app's own request. Do not depend on a snapshot
        // of delivered notifications before asking the notification center to remove it.
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
        ControlCenter.shared.reloadControls(ofKind: adjustment.controlKind)
        return .result()
    }
}

enum ConnectivityBridge {
    static let staleAge: TimeInterval = 60

    @MainActor
    static func send(_ setting: String, onScheduled: (() -> Void)? = nil) async throws {
        guard ConnectivitySetting(rawValue: setting) != nil else { throw BridgeError.invalidSetting }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { throw BridgeError.permission }
        let token = UUID().uuidString.lowercased()
        let content = UNMutableNotificationContent()
        content.title = "ClearControl"
        content.body = setting
        content.subtitle = token
        content.sound = nil
        // Preserve the delivery mode already demonstrated on the user's device.
        content.interruptionLevel = .timeSensitive
        try await center.add(UNNotificationRequest(identifier: "clearcontrol." + token, content: content, trigger: nil))
        onScheduled?()
        // The send path above is intentionally the same immediate scheduling path
        // as 0.1.0. Cleanup is a best-effort fallback independent of the Shortcut
        // returning an identifier. Keep the intent alive during this bounded grace
        // period so iOS can deliver the notification and start the automation.
        let identifier = "clearcontrol." + token
        do {
            try await Task.sleep(nanoseconds: 2_500_000_000)
        } catch {
            // Do not remove too early if the intent is cancelled.
            return
        }
        center.removeDeliveredNotifications(withIdentifiers: [identifier])

        // Removal is asynchronous. One bounded follow-up handles slow delivery
        // and removes stale requests left by previous interrupted invocations.
        do { try await Task.sleep(nanoseconds: 500_000_000) } catch { return }
        let delivered = await center.deliveredNotifications()
        let residual = delivered.filter {
            $0.request.identifier == identifier ||
            ($0.request.content.title == "ClearControl" &&
             ConnectivitySetting(rawValue: $0.request.content.body) != nil &&
             Date().timeIntervalSince($0.date) > staleAge)
        }.map { $0.request.identifier }
        if !residual.isEmpty { center.removeDeliveredNotifications(withIdentifiers: residual) }
        if let adjustment = ConnectivitySetting(rawValue: setting) {
            ControlCenter.shared.reloadControls(ofKind: adjustment.controlKind)
        }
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
