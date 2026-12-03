import SwiftUI
import WidgetKit
import AppIntents

@main struct ClearControlBundle: WidgetBundle {
    var body: some Widget {
        WiFiControl()
        DataControl()
    }
}

struct WiFiControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.wifi") {
            ControlWidgetButton(action: ConnectivityIntent(setting: "wifi")) {
                Label("Wi-Fi", symbol: "cc_wifi")
            }
        }.displayName("Wi-Fi").description("Solicita alternar Wi-Fi mediante Atajos.")
    }
}

struct DataControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.data") {
            ControlWidgetButton(action: ConnectivityIntent(setting: "datos")) {
                Label("Datos móviles", symbol: "cc_data")
            }
        }.displayName("Datos móviles").description("Solicita alternar datos móviles mediante Atajos.")
    }
}
