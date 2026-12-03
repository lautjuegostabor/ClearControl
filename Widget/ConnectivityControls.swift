import SwiftUI
import WidgetKit
import AppIntents
import Foundation

@main struct ClearControlBundle: WidgetBundle {
    var body: some Widget {
        WiFiControl()
        DataControl()
        BluetoothControl()
        AirplaneControl()
        FlashlightControl()
        OrientationControl()
        HotspotControl()
        LowPowerControl()
    }
}

struct WiFiControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.wifi", provider: VisualStateProvider(setting: "wifi")) { enabled in
            ControlWidgetToggle("Wi-Fi", isOn: enabled, action: VisualConnectivityIntent(setting: "wifi")) { isOn in
                Label(isOn ? "Activado" : "Desactivado", image: isOn ? "cc_wifi" : "cc_wifi_off")
            }
            .tint(.blue)
        }.displayName("Wi-Fi").description("Alterna mediante Atajos. El estado visual es local y puede diferir del sistema.")
    }
}

struct DataControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.data", provider: VisualStateProvider(setting: "datos")) { enabled in
            ControlWidgetToggle("Datos móviles", isOn: enabled, action: VisualConnectivityIntent(setting: "datos")) { isOn in
                Label(isOn ? "Activado" : "Desactivado", image: isOn ? "cc_data" : "cc_data_off")
            }
            .tint(.green)
        }.displayName("Datos móviles").description("Alterna mediante Atajos. El estado visual es local y puede diferir del sistema.")
    }
}

struct BluetoothControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.bluetooth", provider: VisualStateProvider(setting: "bluetooth")) { enabled in
            ControlWidgetToggle("Bluetooth", isOn: enabled, action: VisualConnectivityIntent(setting: "bluetooth")) { isOn in
                Label(isOn ? "Activado" : "Desactivado", image: isOn ? "cc_bluetooth" : "cc_bluetooth_off")
            }
            .tint(.purple)
        }.displayName("Bluetooth").description("Alterna mediante Atajos. El estado visual es local y puede diferir del sistema.")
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
