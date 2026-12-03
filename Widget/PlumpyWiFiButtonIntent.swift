import AppIntents
import Foundation
import WidgetKit
import SwiftUI

enum PlumpyWiFiState {
    static let kind = "com.clearcontrol.app.wifi.plumpy.v3"
    private static let key = "clearcontrol.wifi.plumpy.v3.enabled"
    private static var store: PlumpyWiFiSnapshotStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return PlumpyWiFiSnapshotStore(url: base.appendingPathComponent("ClearControl/plumpy-state-v1"),
                                       defaults: .standard, key: key)
    }
    static var enabled: Bool { store.read() }
    @MainActor static func set(_ value: Bool) {
        store.write(value)
        ControlCenter.shared.reloadControls(ofKind: kind)
        ControlCenter.shared.reloadControls(ofKind: PlumpyWiFiNativeControl.kind)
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
                    PlumpyGlyph.image(enabled ? .white : .black)
                }
            }
        }
        .displayName("Wi-Fi Plumpy")
        .description("Símbolo blanco al activar, negro al desactivar. Estado local de la solicitud a Atajos.")
    }
}


// Native selected platter: white when selected, translucent otherwise.
// Both Wi-Fi controls share their local last-requested state.
struct PlumpyWiFiNativeIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Alternar Wi-Fi Plumpy nativo"
    static let isDiscoverable = false
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Activado") var value: Bool
    init() {}

    @MainActor func perform() async throws -> some IntentResult {
        let requested = value
        try await ConnectivityBridge.send("wifi") {
            PlumpyWiFiState.set(requested)
        }
        ControlCenter.shared.reloadControls(ofKind: PlumpyWiFiNativeControl.kind)
        return .result()
    }
}

struct PlumpyWiFiNativeControl: ControlWidget {
    static let kind = "com.clearcontrol.app.wifi.plumpy.native.v1"
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind, provider: PlumpyWiFiProvider()) { enabled in
            ControlWidgetToggle("Wi-Fi Plumpy", isOn: enabled, action: PlumpyWiFiNativeIntent()) { isOn in
                Label {
                    Text(isOn ? "Wi-Fi ON" : "Wi-Fi OFF")
                } icon: {
                    PlumpyGlyph.image(isOn ? .activeBlack : .white)
                }
            }
            .tint(.black)
        }
        .displayName("Wi-Fi Plumpy · Fondo blanco")
        .description("Estado activo: fondo blanco nativo y símbolo negro. Inactivo: fondo translúcido y símbolo blanco.")
    }
}


// Keep the symbol's catalog identity across the WidgetKit serialization boundary.
// Intrinsic multicolor alpha and the separate native selected asset remain available.
private enum PlumpyGlyph {
    case black, white, activeBlack

    var name: String {
        switch self {
        case .black: return "cc_wifi_plumpy_black"
        case .white: return "cc_wifi_plumpy_white"
        case .activeBlack: return "cc_wifi_plumpy_active"
        }
    }
    var color: Color { self == .white ? .white : .black }
    var alpha: Double { self == .activeBlack ? 0.75 : 1 }

    @MainActor static func image(_ glyph: Self) -> some View {
        Image(glyph.name)
            .renderingMode(.original)
            .symbolRenderingMode(.palette)
            .foregroundStyle(glyph.color.opacity(glyph.alpha), glyph.color.opacity(0.34902))
    }
}
