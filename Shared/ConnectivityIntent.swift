import Foundation
import AppIntents
import UserNotifications
import WidgetKit
import UIKit

struct ConnectivityIntent: AppIntent {
    static let title: LocalizedStringResource = "Ejecutar acción ClearControl"
    static var isDiscoverable = false
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Ajuste") var setting: String
    init() {}
    init(setting: String) { self.setting = setting }
    @MainActor func perform() async throws -> some IntentResult {
        try await ConnectivityBridge.send(setting, fast: setting == "lector_qr" || setting == "qr")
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

// Read-only refresh: never toggles a system setting or substitutes a cache for a fresh reading.
@MainActor
enum RefreshAllControlsService {
    struct Report {
        let lowPower: Bool
        let charging: Bool?
        let batteryEventPublished: Bool
    }
    static func run() async -> Report {
        defer { ControlCenter.shared.reloadAllControls() }
        let device = UIDevice.current
        let previousMonitoring = device.isBatteryMonitoringEnabled
        device.isBatteryMonitoringEnabled = true
        defer { device.isBatteryMonitoringEnabled = previousMonitoring }
        var charging: Bool?
        for attempt in 0..<4 {
            switch device.batteryState {
            case .charging, .full: charging = true
            case .unplugged: charging = false
            default: break
            }
            if charging != nil || Task.isCancelled { break }
            if attempt < 3 { try? await Task.sleep(nanoseconds: 100_000_000) }
        }
        var published = false
        if let charging, !Task.isCancelled {
            do {
                try await BatteryEventState.update(charging, reload: false)
                published = true
            } catch {
                // A failed publication does not prevent the WidgetKit redraw.
            }
        }
        return Report(lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled, charging: charging, batteryEventPublished: published)
    }
}

struct RefreshAllControlsIntent: AppIntent {
    static let title: LocalizedStringResource = "Actualizar controles ClearControl"
    static let description = IntentDescription("Recarga los controles y consulta la batería. No confirma otros ajustes del sistema.")
    static var openAppWhenRun: Bool = false
    @MainActor func perform() async throws -> some IntentResult {
        _ = await RefreshAllControlsService.run()
        return .result()
    }
}

// Explicit charger events use the same authorized app/extension notification channel.
enum BatteryEventState {
    static let key = "clearcontrol.battery.event.v1"
    static let marker = "clearcontrol.battery.state"
    static let title = "ClearControl batería"

    @MainActor static func update(_ charging: Bool, reload: Bool = true) async throws {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { throw BridgeError.permission }
        UserDefaults.standard.set(charging, forKey: key)
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = charging ? "conectado" : "desconectado"
        content.sound = nil
        content.interruptionLevel = .passive
        center.removeDeliveredNotifications(withIdentifiers: [marker])
        try await center.add(UNNotificationRequest(identifier: marker, content: content, trigger: nil))
        for _ in 0..<5 {
            let delivered = await center.deliveredNotifications()
            if delivered.contains(where: { $0.request.identifier == marker }) { break }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        if reload { ControlCenter.shared.reloadControls(ofKind: ControlSpec.spec("ahorro").kind) }
    }

    @MainActor static func current() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let delivered = await center.deliveredNotifications()
        if let event = delivered.first(where: { $0.request.identifier == marker && $0.request.content.title == title }) {
            let value = event.request.content.body == "conectado"
            UserDefaults.standard.set(value, forKey: key)
            center.removeDeliveredNotifications(withIdentifiers: [marker])
            return value
        }
        if let explicit = UserDefaults.standard.object(forKey: key) as? Bool { return explicit }
        let device = UIDevice.current
        device.isBatteryMonitoringEnabled = true
        let state = device.batteryState
        device.isBatteryMonitoringEnabled = false
        return state == .charging || state == .full
    }
}

struct SetBatteryChargingIntent: AppIntent {
    static let title: LocalizedStringResource = "Establecer carga de batería ClearControl"
    static let description = IntentDescription("Indica explícitamente si el cargador está conectado o desconectado.")
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Conectado") var connected: Bool
    static var parameterSummary: some ParameterSummary {
        Summary("Establecer cargador conectado: \(\.$connected)")
    }
    @MainActor func perform() async throws -> some IntentResult {
        try await BatteryEventState.update(connected)
        return .result()
    }
}

enum ConnectivityBridge {
    static let staleAge: TimeInterval = 60
    @MainActor static func send(_ setting: String, fast: Bool = false, onScheduled: (() -> Void)? = nil) async throws {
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
        if fast { return }
        defer {
            if let kind = ControlSpec.kind(for: setting) { ControlCenter.shared.reloadControls(ofKind: kind) }
        }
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
