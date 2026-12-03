import SwiftUI
import AppIntents
import WidgetKit

struct ColorLabBundle: WidgetBundle {
    var body: some Widget {
        AccentColorLabControl()
        OriginalColorLabControl()
        ButtonColorLabControl()
        RedWiFiPlainControl()
        RedWiFiRasterControl()
        WiFiDiskControl()
        WiFiScaleSwiftUIControl()
        WiFiScaleUIKitControl()
    }
}

struct ColorLabProvider: ControlValueProvider {
    var previewValue: Bool { false }
    func currentValue() async throws -> Bool { ColorLabState.enabled }
}

// A: omit tint entirely, so the extension's Global Accent Color is used.
struct AccentColorLabControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: ColorLabState.kinds[0], provider: ColorLabProvider()) { enabled in
            ControlWidgetToggle("Color A", isOn: enabled, action: ColorLabToggleIntent()) { isOn in
                Label(isOn ? "A · ON" : "A · OFF", image: isOn ? "cc_wifi" : "cc_wifi_off")
            }
        }
        .displayName("Color A · Acento global")
        .description("Acento global naranja. Solo prueba visual; no cambia Wi-Fi.")
    }
}

// B: intentionally use an original, two-color image rather than a template symbol.
// The system may reject, recolor or shrink it; this tests that limitation directly.
struct OriginalColorLabControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: ColorLabState.kinds[1], provider: ColorLabProvider()) { enabled in
            ControlWidgetToggle("Color B", isOn: enabled, action: ColorLabToggleIntent()) { isOn in
                Label {
                    Text(isOn ? "B · ON" : "B · OFF")
                } icon: {
                    Image(isOn ? "ColorLabOn" : "ColorLabOff")
                        .renderingMode(.original)
                }
            }
        }
        .displayName("Color B · Imagen original")
        .description("Imagen bicolor con círculo propio. Solo prueba visual; no cambia Wi-Fi.")
    }
}

// C: dynamic tint on a button, independent of native toggle fill.
struct ButtonColorLabControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: ColorLabState.kinds[2], provider: ColorLabProvider()) { enabled in
            ControlWidgetButton(action: ColorLabButtonIntent()) {
                Label(enabled ? "Wi-Fi activado" : "Wi-Fi apagado", image: enabled ? "cc_wifi_plumpy_white" : "cc_wifi_plumpy_black")
            }
            .tint(enabled ? Color.white : Color.black)
        }
        .displayName("Wi-Fi Plumpy")
        .description("Alterna Wi-Fi mediante Atajos y cambia el símbolo según el último estado solicitado.")
    }
}

struct WiFiDiskControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: WiFiDiskIntent.kind, provider: WiFiDiskProvider()) { enabled in
            ControlWidgetToggle("Wi-Fi · Disco", isOn: enabled, action: WiFiDiskIntent()) { isOn in
                Label(isOn ? "Disco activo" : "Disco apagado", image: isOn ? "cc_wifi_disk_full" : "cc_wifi")
            }
            .tint(.red)
        }
        .displayName("Wi-Fi · Disco rojo")
        .description("Prueba visual del disco con las ondas caladas. Tocá para alternar la muestra.")
    }
}

private struct WiFiDiskProvider: ControlValueProvider {
    var previewValue: Bool { true }
    func currentValue() async throws -> Bool {
        UserDefaults.standard.object(forKey: WiFiDiskIntent.kind) as? Bool ?? true
    }
}
