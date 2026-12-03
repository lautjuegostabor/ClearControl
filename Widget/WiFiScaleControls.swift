import AppIntents
import SwiftUI
import UIKit
import WidgetKit

enum WiFiScaleProbe {
    static let swiftUIKind = "com.clearcontrol.app.wifi.scale.swiftui"
    static let uiKitKind = "com.clearcontrol.app.wifi.scale.uikit"
}

private struct WiFiScaleProvider: ControlValueProvider {
    var previewValue: Bool { true }
    func currentValue() async throws -> Bool {
        UserDefaults.standard.object(forKey: WiFiDiskIntent.kind) as? Bool ?? true
    }
}

struct WiFiScaleSwiftUIControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: WiFiScaleProbe.swiftUIKind, provider: WiFiScaleProvider()) { enabled in
            ControlWidgetToggle("Escala A", isOn: enabled, action: WiFiDiskIntent()) { isOn in
                Label {
                    Text(isOn ? "Escala A activa" : "Escala A apagada")
                } icon: {
                    Image(isOn ? "cc_wifi_disk" : "cc_wifi")
                        .imageScale(.large)
                }
            }
            .tint(.red)
        }
        .displayName("Disco · Escala A")
        .description("Mismo disco original, escala large de SwiftUI. No modifica Wi-Fi.")
    }
}

struct WiFiScaleUIKitControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: WiFiScaleProbe.uiKitKind, provider: WiFiScaleProvider()) { enabled in
            ControlWidgetToggle("Escala B", isOn: enabled, action: WiFiDiskIntent()) { isOn in
                Label {
                    Text(isOn ? "Escala B activa" : "Escala B apagada")
                } icon: {
                    if let image = UIImage(named: isOn ? "cc_wifi_disk" : "cc_wifi",
                                           in: Bundle(for: WiFiScaleResource.self),
                                           with: UIImage.SymbolConfiguration(pointSize: 80, weight: .regular, scale: .large)),
                       image.isSymbolImage {
                        Image(uiImage: image).renderingMode(.template)
                    } else {
                        Image(systemName: "exclamationmark.triangle")
                    }
                }
            }
            .tint(.red)
        }
        .displayName("Disco · Escala B")
        .description("Mismo disco original, configuración UIKit de 80 puntos. No modifica Wi-Fi.")
    }
}

private final class WiFiScaleResource: NSObject {}
