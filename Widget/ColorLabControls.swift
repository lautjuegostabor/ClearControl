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
                Label(enabled ? "C · ON" : "C · OFF", image: enabled ? "cc_wifi" : "cc_wifi_off")
            }
            .tint(enabled ? Color.green : Color.purple)
        }
        .displayName("Color C · Botón dinámico")
        .description("Verde activo y violeta inactivo. Solo prueba visual; no cambia Wi-Fi.")
    }
}
