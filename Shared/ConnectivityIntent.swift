import Foundation
import AppIntents
import UserNotifications

struct ConnectivityIntent: AppIntent {
    static let title: LocalizedStringResource = "Solicitar cambio de conectividad"
    static var isDiscoverable = false
    static var supportedModes: IntentModes = .background
    @Parameter(title: "Ajuste") var setting: String
    init() {}
    init(setting: String) { self.setting = setting }

    @MainActor
    func perform() async throws -> some IntentResult {
        try await ConnectivityBridge.send(setting)
        return .result()
    }
}

enum ConnectivityBridge {
    static func send(_ setting: String) async throws {
        guard ["wifi", "datos"].contains(setting) else { throw BridgeError.invalidSetting }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { throw BridgeError.permission }
        let content = UNMutableNotificationContent()
        content.title = "ClearControl"
        content.body = setting
        content.sound = nil
        content.interruptionLevel = .timeSensitive
        try await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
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
