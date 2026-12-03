import Foundation
import AppIntents
import WidgetKit
import os

enum WiFiToggleState {
    static let kind = "com.clearcontrol.app.wifi.plumpy.v2"
    static let log = Logger(subsystem: "com.clearcontrol.app", category: "WiFiToggle")
    private static let enabledKey = "clearcontrol.wifi.dynamic.v1.enabled"
    private static let phaseKey = "clearcontrol.wifi.dynamic.v1.phase"
    static var enabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }
    static var phase: String { UserDefaults.standard.string(forKey: phaseKey) ?? "Sin ejecutar" }
    static func mark(_ phase: String) {
        UserDefaults.standard.set(phase, forKey: phaseKey)
        log.notice("WiFi toggle phase: \(phase, privacy: .public)")
    }
    static func set(_ value: Bool) { UserDefaults.standard.set(value, forKey: enabledKey) }
}

struct WiFiToggleIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Alternar Wi-Fi dinámico"
    static let isDiscoverable = false
    static var openAppWhenRun: Bool = false
    // WidgetKit controls execute in the widget extension by default.
    // Use SDK 26-compatible behavior; explicit execution targets are newer.
    @Parameter(title: "Activado") var value: Bool
    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        WiFiToggleState.mark("Intent iniciado")
        defer { ControlCenter.shared.reloadControls(ofKind: WiFiToggleState.kind) }
        do {
            // Keep the known working bridge and existing automation unchanged.
            try await ConnectivityBridge.send("wifi")
            WiFiToggleState.set(value)
            WiFiToggleState.mark(value ? "Activado · enviado" : "Apagado · enviado")
        } catch {
            WiFiToggleState.mark("Error de envío")
            WiFiToggleState.log.error("WiFi bridge error: \(error.localizedDescription, privacy: .public)")
            throw error
        }
        return .result()
    }
}

struct PlumpyWiFiButtonIntent: AppIntent {
    static let title: LocalizedStringResource = "Alternar Wi-Fi Plumpy"
    static let isDiscoverable = false
    static var openAppWhenRun: Bool = false
    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        let next = !WiFiToggleState.enabled
        WiFiToggleState.mark("Intent iniciado")
        defer { ControlCenter.shared.reloadControls(ofKind: WiFiToggleState.kind) }
        do {
            try await ConnectivityBridge.send("wifi") {
                WiFiToggleState.set(next)
                WiFiToggleState.mark(next ? "Activado · enviado" : "Apagado · enviado")
                ControlCenter.shared.reloadControls(ofKind: WiFiToggleState.kind)
            }
        } catch {
            WiFiToggleState.mark("Error de envío")
            WiFiToggleState.log.error("Plumpy WiFi bridge error: \(error.localizedDescription, privacy: .public)")
            throw error
        }
        return .result()
    }
}
