import SwiftUI
import WidgetKit
import AppIntents
import Foundation

@main struct ClearControlBundle: WidgetBundle {
    var body: some Widget {
        WiFiControl()
        DataControl()
        ExtraControl(setting: .bluetooth, title: "Bluetooth", symbol: "bluetooth")
        ExtraControl(setting: .avion, title: "Modo avión", symbol: "airplane")
        ExtraControl(setting: .linterna, title: "Linterna", symbol: "flashlight.on.fill")
        ExtraControl(setting: .orientacion, title: "Bloqueo de orientación", symbol: "lock.rotation")
        ExtraControl(setting: .hotspot, title: "Compartir Internet", symbol: "personalhotspot")
        LowPowerControl()
    }
}

struct WiFiControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.wifi") {
            ControlWidgetButton(action: ConnectivityIntent(setting: "wifi")) {
                Label("Wi-Fi", image: "cc_wifi")
            }
        }.displayName("Wi-Fi").description("Solicita alternar Wi-Fi mediante Atajos.")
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

struct ExtraControl: ControlWidget {
    let setting: ConnectivitySetting
    let title: LocalizedStringResource
    let symbol: String

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: setting.controlKind) {
            ControlWidgetButton(action: ConnectivityIntent(setting: setting.rawValue)) {
                Label { Text(title) } icon: { Image(systemName: symbol) }
            }
        }.displayName(title).description("Alterna el ajuste mediante su automatización.")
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
