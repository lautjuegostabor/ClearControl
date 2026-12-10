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
        ConnectivityBridge.acknowledge(requestID.lowercased())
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

// Explicit charger events use the same authorized app/extension notification channel.
enum BatteryEventState {
    static let key = "clearcontrol.battery.event.v1"
    static let marker = "clearcontrol.battery.state"
    static let title = "ClearControl batería"

    @MainActor static func update(_ charging: Bool) async throws {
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
        ControlCenter.shared.reloadControls(ofKind: ControlSpec.spec("ahorro").kind)
    }

    // A native read takes precedence over historical charger events.
    // Unknown is not interpreted as unplugged.
    @MainActor static func nativeCharging() async -> Bool? {
        let device = UIDevice.current
        let previous = device.isBatteryMonitoringEnabled
        device.isBatteryMonitoringEnabled = true
        defer { device.isBatteryMonitoringEnabled = previous }
        var state = device.batteryState
        for _ in 0..<2 where state == .unknown {
            try? await Task.sleep(nanoseconds: 50_000_000)
            state = device.batteryState
        }
        switch state {
        case .charging, .full: return true
        case .unplugged: return false
        case .unknown: return nil
        @unknown default: return nil
        }
    }

    @MainActor static func current() async -> Bool {
        let delivered = await UNUserNotificationCenter.current().deliveredNotifications()
        let fallback = consume(delivered)
        if let live = await nativeCharging() {
            UserDefaults.standard.set(live, forKey: key)
            return live
        }
        return fallback
    }

    @MainActor static func consume(_ delivered: [UNNotification]) -> Bool {
        let center = UNUserNotificationCenter.current()
        if let event = delivered.first(where: { $0.request.identifier == marker && $0.request.content.title == title }) {
            let value = event.request.content.body == "conectado"
            UserDefaults.standard.set(value, forKey: key)
            center.removeDeliveredNotifications(withIdentifiers: [marker])
            return value
        }
        if let explicit = UserDefaults.standard.object(forKey: key) as? Bool { return explicit }
        let device = UIDevice.current
        let previous = device.isBatteryMonitoringEnabled
        device.isBatteryMonitoringEnabled = true
        defer { device.isBatteryMonitoringEnabled = previous }
        let state = device.batteryState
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
    @MainActor private static var acknowledgements: [String: Date] = [:]
    @MainActor static func acknowledge(_ token: String) {
        acknowledgements = acknowledgements.filter { Date().timeIntervalSince($0.value) < staleAge }
        acknowledgements[token] = Date()
    }
    @MainActor static func send(_ setting: String, fast: Bool = false, onScheduled: (() -> Void)? = nil) async throws {
        guard ControlSpec.allowedTokens.contains(setting) else { throw BridgeError.invalidSetting }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { throw BridgeError.permission }
        // Also clean expired requests when executing a button, even if the
        // user has no toggle provider visible in Control Center.
        removeStaleRequests(await center.deliveredNotifications())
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
        // A completion running in another process can remove this exact
        // notification without updating our in-memory acknowledgement table.
        // Its disappearance after observed delivery ends the wait, but does
        // not establish that the OS setting really changed.
        let deadline = Date().addingTimeInterval(2.5)
        var observedDelivery = false
        while Date() < deadline {
            if acknowledgements.removeValue(forKey: token) != nil { return }
            let delivered = await center.deliveredNotifications()
            let present = delivered.contains { $0.request.identifier == identifier }
            if observedDelivery && !present { return }
            observedDelivery = observedDelivery || present
            do { try await Task.sleep(nanoseconds: 150_000_000) } catch { return }
        }
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
        let delivered = await center.deliveredNotifications()
        let residual = delivered.filter {
            $0.request.identifier == identifier ||
            ($0.request.content.title == "ClearControl" &&
             ControlSpec.allowedTokens.contains($0.request.content.body) &&
             Date().timeIntervalSince($0.date) > staleAge)
        }.map { $0.request.identifier }
        if !residual.isEmpty { center.removeDeliveredNotifications(withIdentifiers: residual) }
        // Low-power uses the real value, so check again after the grace period.
        if setting.hasPrefix("ahorro_"), let kind = ControlSpec.kind(for: setting) { ControlCenter.shared.reloadControls(ofKind: kind) }
    }
    // The QR fast path returns before cleanup. Remove only old requests
    // matching our own exact correlation protocol on the next provider read.
    // Never remove an in-flight request or unrelated notification.
    @MainActor static func removeStaleRequests(_ delivered: [UNNotification]) {
        let expired = delivered.filter { item in
            let request = item.request
            let token = request.content.subtitle
            return UUID(uuidString: token) != nil &&
                request.identifier == "clearcontrol." + token.lowercased() &&
                request.content.title == "ClearControl" &&
                ControlSpec.allowedTokens.contains(request.content.body) &&
                Date().timeIntervalSince(item.date) > staleAge
        }.map { $0.request.identifier }
        if !expired.isEmpty {
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: expired)
        }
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
