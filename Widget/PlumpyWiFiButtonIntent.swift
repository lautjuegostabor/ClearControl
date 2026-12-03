import AppIntents
import Foundation
import WidgetKit
import SwiftUI
import UIKit

// Same Bool provider + button + explicit reload pattern as Color C in 0.3.2.
// The intent and provider are both exclusive to this widget extension.
enum PlumpyWiFiState {
    static let kind = "com.clearcontrol.app.wifi.plumpy.v3"
    private static let key = "clearcontrol.wifi.plumpy.v3.enabled"
    static var enabled: Bool { UserDefaults.standard.bool(forKey: key) }
    @MainActor static func set(_ value: Bool) {
        UserDefaults.standard.set(value, forKey: key)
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


// Preserve the SF Symbol representation rather than sending a bitmap/PDF.
// Explicit UIKit palette configuration gives the two annotated layers
// actual alpha components before the system receives the symbol.
private enum PlumpyGlyph {
    case black, white, activeBlack

    var name: String {
        switch self {
        case .black: return "cc_wifi_plumpy_black"
        case .white: return "cc_wifi_plumpy_white"
        case .activeBlack: return "cc_wifi_plumpy_active"
        }
    }
    var color: UIColor { self == .white ? .white : .black }
    var alpha: CGFloat { self == .activeBlack ? 0.75 : 1.0 }

    @MainActor static func image(_ glyph: Self) -> Image {
        let palette = UIImage.SymbolConfiguration(paletteColors: [
            glyph.color.withAlphaComponent(glyph.alpha),
            glyph.color.withAlphaComponent(0.34902)
        ])
        if let source = UIImage(named: glyph.name, in: .main, compatibleWith: nil),
           source.isSymbolImage,
           let configured = source.applyingSymbolConfiguration(palette) {
            return Image(uiImage: configured.withRenderingMode(.alwaysOriginal))
                .renderingMode(.original)
        }
        return Image(glyph.name)
    }
}
