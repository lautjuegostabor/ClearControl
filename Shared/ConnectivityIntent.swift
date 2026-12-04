import Foundation
import AppIntents
import UserNotifications
import WidgetKit

struct ConnectivityIntent: AppIntent {
    static let title: LocalizedStringResource = "Ejecutar acción ClearControl"
    static var isDiscoverable = false
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Ajuste") var setting: String
    init() {}
    init(setting: String) { self.setting = setting }
    @MainActor func perform() async throws -> some IntentResult {
        try await ConnectivityBridge.send(setting)
        return .result()
    }
}

// Used by the existing notification automation. The correlation ID is unchanged.
struct CompleteConnectivityIntent: AppIntent {
    static let title: LocalizedStringResource = "Finalizar solicitud ClearControl"
    static let description = IntentDescription("Elimina el aviso de la automatización completada y solicita recargar el control.")
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Código del ajuste") var setting: String
    @Parameter(title: "Identificador (subtítulo)") var requestID: String
    static var parameterSummary: some ParameterSummary {
        Summary("Finalizar \(\.$setting) con identificador \(\.$requestID)")
    }
    init() {}
    @MainActor func perform() async throws -> some IntentResult {
        guard let kind = ControlSpec.kind(for: setting) else { throw BridgeError.invalidSetting }
        guard UUID(uuidString: requestID) != nil else { throw BridgeError.invalidIdentifier }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["clearcontrol." + requestID.lowercased()])
        ControlCenter.shared.reloadControls(ofKind: kind)
        return .result()
    }
}

// Triggered by both Charger automations, no process or timer stays alive.
struct RefreshBatteryControlIntent: AppIntent {
    static let title: LocalizedStringResource = "Actualizar icono de batería ClearControl"
    static let description = IntentDescription("Recarga el control de ahorro y su símbolo de carga. Usar al conectar y desconectar el cargador.")
    static var openAppWhenRun: Bool = false
    @MainActor func perform() async throws -> some IntentResult {
        ControlCenter.shared.reloadControls(ofKind: ControlSpec.spec("ahorro").kind)
        return .result()
    }
}

enum ConnectivityBridge {
    static let staleAge: TimeInterval = 60
    @MainActor static func send(_ setting: String, onScheduled: (() -> Void)? = nil) async throws {
        guard ControlSpec.allowedTokens.contains(setting) else { throw BridgeError.invalidSetting }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { throw BridgeError.permission }
        let token = UUID().uuidString.lowercased()
        let content = UNMutableNotificationContent()
        content.title = "ClearControl"
        content.body = setting
        content.subtitle = token
        content.sound = nil
        content.interruptionLevel = .timeSensitive
        let identifier = "clearcontrol." + token
        try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
        onScheduled?()
        do { try await Task.sleep(nanoseconds: 2_500_000_000) } catch { return }
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
        do { try await Task.sleep(nanoseconds: 500_000_000) } catch { return }
        let delivered = await center.deliveredNotifications()
        let residual = delivered.filter {
            $0.request.identifier == identifier ||
            ($0.request.content.title == "ClearControl" &&
             ControlSpec.allowedTokens.contains($0.request.content.body) &&
             Date().timeIntervalSince($0.date) > staleAge)
        }.map { $0.request.identifier }
        if !residual.isEmpty { center.removeDeliveredNotifications(withIdentifiers: residual) }
        if let kind = ControlSpec.kind(for: setting) { ControlCenter.shared.reloadControls(ofKind: kind) }
    }
    @MainActor static func clearDeliveredRequests() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.deliveredNotifications().filter {
            $0.request.content.title == "ClearControl" && ControlSpec.allowedTokens.contains($0.request.content.body)
        }.map { $0.request.identifier }
        if !ids.isEmpty { center.removeDeliveredNotifications(withIdentifiers: ids) }
    }
}

enum BridgeError: LocalizedError {
    case invalidSetting, invalidIdentifier, permission, unsupportedRecording
    var errorDescription: String? {
        switch self {
        case .invalidSetting: return "Ajuste desconocido."
        case .invalidIdentifier: return "El identificador debe ser el subtítulo de la notificación."
        case .permission: return "Abrí ClearControl y autorizá las notificaciones."
        case .unsupportedRecording: return "Usá el control original de iOS. No hay una acción de grabación del sistema verificada en Atajos."
        }
    }
}
