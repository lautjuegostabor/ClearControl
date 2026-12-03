import AppIntents
import Foundation
import WidgetKit
import SwiftUI

// Same Bool provider + button + explicit reload pattern as Color C in 0.3.2.
// The intent and provider are both exclusive to this widget extension.
enum PlumpyWiFiState {
    static let kind = "com.clearcontrol.app.wifi.plumpy.v3"
    private static let key = "clearcontrol.wifi.plumpy.v3.enabled"
    static var enabled: Bool { UserDefaults.standard.bool(forKey: key) }
    @MainActor static func set(_ value: Bool) {
        UserDefaults.standard.set(value, forKey: key)
        ControlCenter.shared.reloadControls(ofKind: kind)
    }
}

struct PlumpyWiFiProvider: ControlValueProvider {
    var previewValue: Bool { false }
    func currentValue() async throws -> Bool { PlumpyWiFiState.enabled }
}

struct PlumpyWiFiButtonIntent: AppIntent {
    static let title: LocalizedStringResource = "Alternar Wi-Fi Plumpy"
    static let isDiscoverable = false
    static var openAppWhenRun: Bool = false
    init() {}

    @MainActor func perform() async throws -> some IntentResult {
        let previous = PlumpyWiFiState.enabled
        do {
            try await ConnectivityBridge.send("wifi") {
                PlumpyWiFiState.set(!previous)
            }
        } catch {
            PlumpyWiFiState.set(previous)
            throw error
        }
        ControlCenter.shared.reloadControls(ofKind: PlumpyWiFiState.kind)
        return .result()
    }
}

struct PlumpyWiFiControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: PlumpyWiFiState.kind, provider: PlumpyWiFiProvider()) { enabled in
            ControlWidgetButton(action: PlumpyWiFiButtonIntent()) {
                Label {
                    Text(enabled ? "Wi-Fi ON" : "Wi-Fi OFF")
                } icon: {
                    Image(enabled ? "cc_wifi_plumpy_white" : "cc_wifi_plumpy_black")
                        .renderingMode(.original)
                        .symbolRenderingMode(.multicolor)
                }
            }
            .tint(enabled ? Color.white : Color.black)
        }
        .displayName("Wi-Fi Plumpy")
        .description("Símbolo blanco al activar, negro al desactivar. Estado local de la solicitud a Atajos.")
    }
}
