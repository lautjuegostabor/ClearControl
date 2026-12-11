import Foundation
import UserNotifications
import WidgetKit

enum AppearanceMode: String, CaseIterable {
    case pastel
    case black
    case coloridoSmall
    case favoritesGreen
    case favoritesBlue
    var title: String {
        switch self {
        case .pastel: return "Pastel"
        case .black: return "Negro"
        case .coloridoSmall: return "Colorido Small"
        case .favoritesGreen: return "Favorites · Verde"
        case .favoritesBlue: return "Favorites · Celeste"
        }
    }
    var previewResource: String {
        switch self {
        case .pastel: return "preview-pastel"
        case .black: return "preview-negro"
        case .coloridoSmall: return "preview-colorido-small"
        case .favoritesGreen: return "preview-favorites-green"
        case .favoritesBlue: return "preview-favorites-blue"
        }
    }
    var subtitle: String {
        switch self {
        case .pastel: return "Colores suaves"
        case .black: return "Monocromático"
        case .coloridoSmall: return "Colores suaves · Wi-Fi celeste alternativo"
        case .favoritesGreen: return "Plumpy alternativo · Wi-Fi verde"
        case .favoritesBlue: return "Plumpy alternativo · Wi-Fi celeste"
        }
    }
    var isFavorites: Bool { self == .favoritesGreen || self == .favoritesBlue }
    func symbol(_ original: String) -> String {
        if self == .coloridoSmall { return original + "_small" }
        if self == .favoritesGreen && original == "cc_wifi_alt_on" { return "cc_wifi_alt_on_green" }
        if isFavorites {
            switch original {
            case "cc_linterna_on", "cc_linterna_off", "cc_rotacion_on", "cc_rotacion_off", "cc_vpn_off", "cc_lector_qr_button", "cc_punto_blanco_on", "cc_punto_blanco_off", "cc_chatgpt_button", "cc_avion_on", "cc_avion_off", "cc_ahorro_charging", "cc_ahorro_off", "cc_ahorro_on", "cc_hotspot_on", "cc_hotspot_off", "cc_datos_on", "cc_datos_off", "cc_airdrop_off", "cc_airdrop_on": return original + "_favorites"
            default: break
            }
        }
        return original
    }
}

// Same app/extension transport already validated by the charger events.
// No new entitlements, App Groups, network calls or shortcut actions.
@MainActor
enum AppearancePreference {
    private static let key = "clearcontrol.appearance.v1"
    private static let timestampKey = "clearcontrol.appearance.timestamp.v1"
    private static let markerPrefix = "clearcontrol.appearance."
    private static let title = "ClearControl apariencia"

    static var saved: AppearanceMode {
        AppearanceMode(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .pastel
    }

    private static func events(_ delivered: [UNNotification]) -> [UNNotification] {
        delivered.filter {
            $0.request.identifier.hasPrefix(markerPrefix) &&
            $0.request.content.title == title &&
            AppearanceMode(rawValue: $0.request.content.body) != nil
        }
    }

    static func apply(_ mode: AppearanceMode) async throws {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
            throw BridgeError.permission
        }
        let identifier = markerPrefix + UUID().uuidString.lowercased()
        let old = events(await center.deliveredNotifications()).map { $0.request.identifier }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = mode.rawValue
        content.sound = nil
        content.interruptionLevel = .passive
        try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
        // Do not remove the previous event until a newer one is scheduled.
        // The extension may already have consumed the new event when checked.
        if !old.isEmpty { center.removeDeliveredNotifications(withIdentifiers: old) }
        for _ in 0..<5 {
            if (await center.deliveredNotifications()).contains(where: { $0.request.identifier == identifier }) { break }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        UserDefaults.standard.set(mode.rawValue, forKey: key)
        ControlCenter.shared.reloadAllControls()
    }

    static func current() async -> AppearanceMode {
        let delivered = await UNUserNotificationCenter.current().deliveredNotifications()
        return consume(delivered)
    }

    static func consume(_ list: [UNNotification]) -> AppearanceMode {
        let center = UNUserNotificationCenter.current()
        let delivered = events(list)
        if let event = delivered.max(by: { $0.date < $1.date }),
           let mode = AppearanceMode(rawValue: event.request.content.body) {
            let stamp = event.date.timeIntervalSince1970
            if stamp >= UserDefaults.standard.double(forKey: timestampKey) {
                UserDefaults.standard.set(mode.rawValue, forKey: key)
                UserDefaults.standard.set(stamp, forKey: timestampKey)
            }
            center.removeDeliveredNotifications(withIdentifiers: delivered.map { $0.request.identifier })
        }
        return saved
    }
}
