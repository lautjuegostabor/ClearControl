import SwiftUI
import WidgetKit
import AppIntents
import Foundation

@main struct ClearControlBundle: WidgetBundle {
    var body: some Widget {
        WiFiControl()
        ExperimentalWiFiControl()
        DataControl()
        BluetoothControl()
        AirplaneControl()
        FlashlightControl()
        OrientationControl()
        HotspotControl()
        LowPowerControl()
        ColorLabBundle().body
    }
}

struct WiFiControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.wifi") {
            ControlWidgetButton(action: ConnectivityIntent(setting: "wifi")) {
                Label("Wi-Fi", image: "cc_wifi")
            }
        }.displayName("Wi-Fi").description("Botón original: solicita alternar Wi-Fi mediante Atajos.")
    }
}

struct DataControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.data") {
            ControlWidgetButton(action: ConnectivityIntent(setting: "datos")) {
                Label("Datos móviles", image: "cc_data")
            }
        }.displayName("Datos móviles").description("Solicita alternar datos móviles mediante Atajos.")
    }
}

struct BluetoothControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.bluetooth") {
            ControlWidgetButton(action: ConnectivityIntent(setting: "bluetooth")) {
                Label("Bluetooth", systemImage: "bluetooth")
            }
        }.displayName("Bluetooth").description("Alterna el ajuste mediante su automatización.")
    }
}

struct AirplaneControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.avion") {
            ControlWidgetButton(action: ConnectivityIntent(setting: "avion")) {
                Label("Modo avión", systemImage: "airplane")
            }
        }.displayName("Modo avión").description("Alterna el ajuste mediante su automatización.")
    }
}

struct FlashlightControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.linterna") {
            ControlWidgetButton(action: ConnectivityIntent(setting: "linterna")) {
                Label("Linterna", systemImage: "flashlight.on.fill")
            }
        }.displayName("Linterna").description("Alterna el ajuste mediante su automatización.")
    }
}

struct OrientationControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.orientacion") {
            ControlWidgetButton(action: ConnectivityIntent(setting: "orientacion")) {
                Label("Bloqueo de orientación", systemImage: "lock.rotation")
            }
        }.displayName("Bloqueo de orientación").description("Alterna el ajuste mediante su automatización.")
    }
}

struct HotspotControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.hotspot") {
            ControlWidgetButton(action: ConnectivityIntent(setting: "hotspot")) {
                Label("Compartir Internet", systemImage: "personalhotspot")
            }
        }.displayName("Compartir Internet").description("Alterna el ajuste mediante su automatización.")
    }
}

struct LowPowerValueProvider: ControlValueProvider {
    var previewValue: Bool { false }
    func currentValue() async throws -> Bool {
        ProcessInfo.processInfo.isLowPowerModeEnabled
    }
}

struct LowPowerControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.ahorro", provider: LowPowerValueProvider()) { enabled in
            ControlWidgetToggle("Ahorro de batería", isOn: enabled, action: LowPowerIntent()) { isOn in
                Label(isOn ? "Activado" : "Desactivado", systemImage: "battery.50percent")
            }
        }.displayName("Ahorro de batería").description("Lee el estado real de ahorro de batería de iOS al actualizarse.")
    }
}

struct ExperimentalWiFiValue {
    let enabled: Bool
    let phase: String
}

struct ExperimentalWiFiProvider: ControlValueProvider {
    var previewValue: ExperimentalWiFiValue { .init(enabled: true, phase: "Vista previa") }
    func currentValue() async throws -> ExperimentalWiFiValue {
        let enabled = WiFiToggleState.enabled
        WiFiToggleState.log.notice("Provider read enabled: \(enabled, privacy: .public)")
        return .init(enabled: enabled, phase: WiFiToggleState.phase)
    }
}

struct ExperimentalWiFiControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: WiFiToggleState.kind, provider: ExperimentalWiFiProvider()) { snapshot in
            ControlWidgetButton(action: PlumpyWiFiButtonIntent(next: !snapshot.enabled)) {
                Label {
                    Text(snapshot.enabled ? "Wi-Fi activado" : "Wi-Fi apagado")
                } icon: {
                    Image(snapshot.enabled ? "cc_wifi_plumpy_white" : "cc_wifi_plumpy_black")
                        .renderingMode(.original)
                        .symbolRenderingMode(.multicolor)
                }
            }
        }
        .displayName("Wi-Fi Plumpy")
        .description("Botón translúcido; símbolos multicolor de color fijo, según la última solicitud enviada a Atajos.")
    }
}
