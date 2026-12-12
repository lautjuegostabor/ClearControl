import Foundation
import AppIntents
import UserNotifications
import WidgetKit
import UIKit

@_silgen_name("cc_action_ack_register") private func ccActionAckRegister(_ name: UnsafePointer<CChar>) -> Int32
@_silgen_name("cc_action_ack_check") private func ccActionAckCheck(_ token: Int32) -> Int32
@_silgen_name("cc_action_ack_cancel") private func ccActionAckCancel(_ token: Int32)
@_silgen_name("cc_action_ack_post") private func ccActionAckPost(_ name: UnsafePointer<CChar>)

private enum ActionCompletionSignal {
    static func name(_ uuid: String) -> String { "com.grimoire.action.completed." + uuid.lowercased() }
    static func register(_ uuid: String) -> Int32 { name(uuid).withCString { ccActionAckRegister($0) } }
    static func post(_ uuid: String) { name(uuid).withCString { ccActionAckPost($0) } }
}

struct GrimoireExecuteControlIntent: AppIntent {
    static let title: LocalizedStringResource = "Ejecutar acción Grimoire"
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
struct GrimoireCompleteControlIntent: AppIntent {
    static let title: LocalizedStringResource = "Finalizar solicitud Grimoire"
    static let description = IntentDescription("Elimina el aviso de la automatización completada y solicita recargar el control.")
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Código del ajuste") var setting: String
    @Parameter(title: "Identificador (subtítulo)") var requestID: String
    static var parameterSummary: some ParameterSummary {
        Summary("Finalizar \(\.$setting) con identificador \(\.$requestID)")
    }
    init() {}
    @MainActor func perform() async throws -> some IntentResult {
        let kinds = ControlSpec.kinds(for: setting)
        guard !kinds.isEmpty else { throw BridgeError.invalidSetting }
        guard UUID(uuidString: requestID) != nil else { throw BridgeError.invalidIdentifier }
        ConnectivityBridge.acknowledge(requestID.lowercased())
        let identifier = "grimoire." + requestID.lowercased()
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
        ActionCompletionSignal.post(requestID)
        for kind in kinds { ControlCenter.shared.reloadControls(ofKind: kind) }
        return .result()
    }
}

// Triggered by both Charger automations, no process or timer stays alive.
struct GrimoireReloadBatteryControlIntent: AppIntent {
    static let title: LocalizedStringResource = "Actualizar icono de batería Grimoire"
    static let description = IntentDescription("Recarga el control de ahorro y su símbolo de carga. Usar al conectar y desconectar el cargador.")
    static var openAppWhenRun: Bool = false
    @MainActor func perform() async throws -> some IntentResult {
        ControlCenter.shared.reloadControls(ofKind: ControlSpec.spec("ahorro").kind)
        return .result()
    }
}

// Explicit charger events use the same authorized app/extension notification channel.
enum BatteryEventState {
    static let key = "grimoire.battery.event.v1"
    static let marker = "grimoire.battery.state"
    static let title = "Grimoire batería"
    private static let timestampKey = "grimoire.battery.observation.timestamp.v1"

    @MainActor private static func save(_ value: Bool, at timestamp: Double) {
        let defaults = UserDefaults.standard
        guard timestamp.isFinite, timestamp >= defaults.double(forKey: timestampKey) else { return }
        defaults.set(value, forKey: key)
        defaults.set(timestamp, forKey: timestampKey)
    }

    @MainActor static func update(_ charging: Bool) async throws {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { throw BridgeError.permission }
        let timestamp = Date().timeIntervalSince1970
        save(charging, at: timestamp)
        let content = UNMutableNotificationContent()
        content.userInfo = ["observedAt": timestamp]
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
    @MainActor private static var nativeRead: Task<Bool?, Never>?
    @MainActor static func nativeCharging() async -> Bool? {
        if let pending = nativeRead { return await pending.value }
        let pending = Task { @MainActor () -> Bool? in
            let device = UIDevice.current
            let previous = device.isBatteryMonitoringEnabled
            device.isBatteryMonitoringEnabled = true
            defer {
                device.isBatteryMonitoringEnabled = previous
                nativeRead = nil
            }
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
        nativeRead = pending
        return await pending.value
    }

    @MainActor static func current() async -> Bool {
        let delivered = await UNUserNotificationCenter.current().deliveredNotifications()
        return await resolve(delivered)
    }

    @MainActor static func resolve(_ delivered: [UNNotification]) async -> Bool {
        _ = consume(delivered)
        let started = Date().timeIntervalSince1970
        if let live = await nativeCharging() {
            save(live, at: started)
            // A newer charger automation may have completed during the read.
            return UserDefaults.standard.object(forKey: key) as? Bool ?? live
        }
        // Read the current fallback, not an earlier captured event: another
        // actor invocation might have accepted a newer observation while awaiting.
        return UserDefaults.standard.object(forKey: key) as? Bool ?? false
    }

    @MainActor static func consume(_ delivered: [UNNotification]) -> Bool {
        let center = UNUserNotificationCenter.current()
        if let event = delivered.first(where: {
            $0.request.identifier == marker && $0.request.content.title == title &&
            ["conectado", "desconectado"].contains($0.request.content.body)
        }) {
            let now = Date().timeIntervalSince1970
            let stamp = (event.request.content.userInfo["observedAt"] as? NSNumber)?.doubleValue ?? event.date.timeIntervalSince1970
            if stamp <= now + 1 {
                save(event.request.content.body == "conectado", at: stamp)
            }
            center.removeDeliveredNotifications(withIdentifiers: [marker])
        }
        return UserDefaults.standard.object(forKey: key) as? Bool ?? false
    }
}

struct GrimoireSetChargingIntent: AppIntent {
    static let title: LocalizedStringResource = "Establecer carga de batería Grimoire"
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
        let token = UUID().uuidString.lowercased()
        // Register before dispatch: even a very fast completion is observable.
        // If Darwin registration is denied, the original cleanup path remains.
        let ackToken = ActionCompletionSignal.register(token)
        defer { ccActionAckCancel(ackToken) }
        let content = UNMutableNotificationContent()
        content.title = "Grimoire"
        content.body = setting
        content.subtitle = token
        content.sound = nil
        content.interruptionLevel = .timeSensitive
        let identifier = "grimoire." + token
        try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
        onScheduled?()
        // Keep QR dispatch immediate, but do not abandon its request
        // without the same bounded cleanup used by other actions.
        // The notification is already scheduled before any wait.
        // A completion running in another process can remove this exact
        // notification without updating our in-memory acknowledgement table.
        // Its disappearance after observed delivery ends the wait, but does
        // not establish that the OS setting really changed.
        let deadline = Date().addingTimeInterval(2.5)
        var observedDelivery = false
        while Date() < deadline {
            let localAck = acknowledgements.removeValue(forKey: token) != nil
            let crossProcessAck = ackToken >= 0 && ccActionAckCheck(ackToken) != 0
            if localAck || crossProcessAck {
                // Remove from the originating notification center as well.
                // A completion in the containing app may have a distinct center.
                center.removeDeliveredNotifications(withIdentifiers: [identifier])
                for kind in ControlSpec.kinds(for: setting) { ControlCenter.shared.reloadControls(ofKind: kind) }
                return
            }
            let delivered = await center.deliveredNotifications()
            removeStaleRequests(delivered)
            let present = delivered.contains { $0.request.identifier == identifier }
            if observedDelivery && !present { return }
            observedDelivery = observedDelivery || present
            do { try await Task.sleep(nanoseconds: 150_000_000) } catch { return }
        }
        // Renewal uses a longer automation. The acknowledgement is receipt only;
        // never remove its request merely because the short control wait expired.
        if setting == "renovar_firma" {
            removeStaleRequests(await center.deliveredNotifications())
            return
        }
        // A request not yet observed as delivered may still be queued by iOS.
        // Do not cancel its opportunity to trigger the existing automation.
        let remaining = await center.deliveredNotifications()
        if observedDelivery || remaining.contains(where: { $0.request.identifier == identifier }) {
            center.removeDeliveredNotifications(withIdentifiers: [identifier])
        }
        removeStaleRequests(remaining)
        // Low-power uses the real value, so check again after the grace period.
        if setting.hasPrefix("ahorro_"), let kind = ControlSpec.kind(for: setting) { ControlCenter.shared.reloadControls(ofKind: kind) }
    }
    // Keep the existing Shortcuts filter protocol intact; only match
    // notifications we actually own, not unrelated signing warnings.
    static func isActionRequest(_ request: UNNotificationRequest) -> Bool {
        let token = request.content.subtitle
        return UUID(uuidString: token) != nil &&
            request.identifier == "grimoire." + token.lowercased() &&
            request.content.title == "Grimoire" &&
            ControlSpec.allowedTokens.contains(request.content.body)
    }
    @MainActor static func removeStaleRequests(_ delivered: [UNNotification]) {
        let expired = delivered.filter {
            isActionRequest($0.request) && Date().timeIntervalSince($0.date) > staleAge
        }.map { $0.request.identifier }
        if !expired.isEmpty {
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: expired)
        }
    }
    @MainActor static func clearDeliveredRequests() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.deliveredNotifications().filter {
            isActionRequest($0.request)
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
        case .permission: return "Abrí Grimoire y autorizá las notificaciones."
        case .unsupportedRecording: return "Usá el control original de iOS. No hay una acción de grabación del sistema verificada en Atajos."
        }
    }
}
