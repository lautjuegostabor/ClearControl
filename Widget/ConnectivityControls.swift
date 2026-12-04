import SwiftUI
import WidgetKit
import AppIntents
import UIKit

private enum ControlState {
    static func read(_ id: String) -> Bool {
        if id == "ahorro" { return ProcessInfo.processInfo.isLowPowerModeEnabled }
        if id == "grabacion" { return false }
        if id == "wifi", UserDefaults.standard.object(forKey: "clearcontrol.native.wifi") == nil {
            return UserDefaults.standard.bool(forKey: "clearcontrol.wifi.plumpy.v3.enabled")
        }
        return UserDefaults.standard.bool(forKey: "clearcontrol.native." + id)
    }
    static func write(_ id: String, _ value: Bool) {
        guard id != "ahorro", id != "grabacion" else { return }
        UserDefaults.standard.set(value, forKey: "clearcontrol.native." + id)
    }
}

struct ControlSnapshot {
    let enabled: Bool
    let charging: Bool
}
struct NativeValueProvider: ControlValueProvider {
    let id: String
    var previewValue: ControlSnapshot { .init(enabled: false, charging: false) }
    func currentValue() async throws -> ControlSnapshot {
        let charging = id == "ahorro" ? await BatteryEventState.current() : false
        return .init(enabled: ControlState.read(id), charging: charging)
    }
}
struct NativeToggleIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Cambiar ajuste ClearControl"
    static let isDiscoverable = false
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Control") var id: String
    @Parameter(title: "Activado") var value: Bool
    init() {}
    init(id: String) { self.id = id }
    @MainActor func perform() async throws -> some IntentResult {
        guard let spec = ControlSpec.find(id), spec.isToggle else { throw BridgeError.invalidSetting }
        guard id != "grabacion" else { throw BridgeError.unsupportedRecording }
        let requested = value
        try await ConnectivityBridge.send(spec.request(requested)) { ControlState.write(id, requested) }
        ControlCenter.shared.reloadControls(ofKind: spec.kind)
        if id == "wifi" {
            for index in 1...6 {
                ControlCenter.shared.reloadControls(ofKind: "com.clearcontrol.app.test.wifi.\(index)")
            }
        }
        return .result()
    }
}

@MainActor
private struct NativeToggle {
    let id: String
    var body: some ControlWidgetConfiguration {
        let spec = ControlSpec.spec(id)
        return StaticControlConfiguration(kind: spec.kind, provider: NativeValueProvider(id: id)) { snapshot in
            ControlWidgetToggle(LocalizedStringResource(stringLiteral: spec.name), isOn: snapshot.enabled, action: NativeToggleIntent(id: id)) { enabled in
                Label {
                    Text(snapshot.charging && id == "ahorro" ? "Cargando" : (enabled ? "Activado" : "Desactivado"))
                } icon: {
                    Image(snapshot.charging && id == "ahorro" ? "cc_ahorro_charging" : (enabled ? (spec.on ?? spec.off) : spec.off))
                        .renderingMode(.original)
                        .symbolRenderingMode(.multicolor)
                }
            }.tint(.black)
        }.displayName(LocalizedStringResource(stringLiteral: spec.name))
        .description(LocalizedStringResource(stringLiteral: id == "grabacion" ? "Sin acción nativa verificada. Usá Grabar pantalla de iOS." : "Control personalizado de ClearControl."))
    }
}
@MainActor
private struct NativeButton {
    let id: String
    var body: some ControlWidgetConfiguration {
        let spec = ControlSpec.spec(id)
        return StaticControlConfiguration(kind: spec.kind) {
            ControlWidgetButton(action: ConnectivityIntent(setting: spec.token)) {
                Label {
                    Text(id == "brillo_min" ? "Ejecutar" : "Abrir")
                } icon: {
                    Image(spec.off)
                        .renderingMode(.original)
                        .symbolRenderingMode(.multicolor)
                }
            }
        }.displayName(LocalizedStringResource(stringLiteral: spec.name))
        .description("Ejecuta la acción asociada en Atajos.")
    }
}

struct RegisteredControl1: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeToggle(id: "avion").body }
}
struct RegisteredControl2: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeToggle(id: "airdrop").body }
}
struct RegisteredControl3: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeToggle(id: "wifi").body }
}
struct RegisteredControl4: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeToggle(id: "datos").body }
}
struct RegisteredControl5: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeToggle(id: "bluetooth").body }
}
struct RegisteredControl6: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeToggle(id: "hotspot").body }
}
struct RegisteredControl7: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeToggle(id: "vpn").body }
}
struct RegisteredControl8: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeToggle(id: "linterna").body }
}
struct RegisteredControl9: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeToggle(id: "rotacion").body }
}
struct RegisteredControl10: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeToggle(id: "ahorro").body }
}
struct RegisteredControl11: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeToggle(id: "nocturna").body }
}
struct RegisteredControl12: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeToggle(id: "grabacion").body }
}
struct RegisteredControl13: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeButton(id: "lector_qr").body }
}
struct RegisteredControl14: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeToggle(id: "punto_blanco").body }
}
struct RegisteredControl15: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeToggle(id: "oscuro").body }
}
struct RegisteredControl16: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeToggle(id: "silencio").body }
}
struct RegisteredControl17: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeButton(id: "brillo_min").body }
}
struct RegisteredControl18: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeToggle(id: "no_molestar").body }
}
struct RegisteredControl19: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeButton(id: "chatgpt").body }
}
struct RegisteredControl20: ControlWidget {
    var body: some ControlWidgetConfiguration { NativeButton(id: "qr").body }
}

struct SystemControlsA: WidgetBundle {
    var body: some Widget {
        RegisteredControl1()
        RegisteredControl2()
        RegisteredControl3()
        RegisteredControl4()
        RegisteredControl5()
        RegisteredControl6()
        RegisteredControl7()
        RegisteredControl8()
        RegisteredControl9()
        RegisteredControl10()
    }
}
struct SystemControlsB: WidgetBundle {
    var body: some Widget {
        RegisteredControl11()
        RegisteredControl12()
        RegisteredControl13()
        RegisteredControl14()
        RegisteredControl15()
        RegisteredControl16()
        RegisteredControl17()
        RegisteredControl18()
        RegisteredControl19()
        RegisteredControl20()
    }
}

@MainActor
private struct WiFiAppearanceTest {
    let index: Int
    private var name: String {
        ["B · Azul original", "C · Azul automático", "D · Capa azul", "E · Tamaño -15%", "F · Tamaño -25%", "G · imageScale small"][index - 1]
    }
    private func asset(_ enabled: Bool) -> String {
        let suffix = enabled ? "on" : "off"
        if index == 3 && enabled { return "cc_test_wifi_tint_on" }
        if index == 4 { return "cc_test_wifi_85_" + suffix }
        if index == 5 { return "cc_test_wifi_75_" + suffix }
        return "cc_wifi_" + suffix
    }
    @ViewBuilder private func glyph(_ enabled: Bool) -> some View {
        let image = Image(asset(enabled))
        switch index {
        case 2:
            image
        case 3:
            if enabled {
                image.symbolRenderingMode(.multicolor)
            } else {
                image.renderingMode(.original).symbolRenderingMode(.multicolor)
            }
        case 6:
            image.renderingMode(.original).symbolRenderingMode(.multicolor).imageScale(.small)
        default:
            image.renderingMode(.original).symbolRenderingMode(.multicolor)
        }
    }
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.test.wifi.\(index)", provider: NativeValueProvider(id: "wifi")) { snapshot in
            ControlWidgetToggle(LocalizedStringResource(stringLiteral: name), isOn: snapshot.enabled, action: NativeToggleIntent(id: "wifi")) { enabled in
                Label {
                    Text(enabled ? "Activado" : "Desactivado")
                } icon: {
                    glyph(enabled)
                }
            }
            .tint(index <= 3 ? .blue : .black)
        }
        .displayName(LocalizedStringResource(stringLiteral: name))
        .description("Prueba de apariencia del símbolo Wi-Fi. Usa la acción Wi-Fi existente.")
    }
}
struct RegisteredAppearanceTest1: ControlWidget {
    var body: some ControlWidgetConfiguration { WiFiAppearanceTest(index: 1).body }
}
struct RegisteredAppearanceTest2: ControlWidget {
    var body: some ControlWidgetConfiguration { WiFiAppearanceTest(index: 2).body }
}
struct RegisteredAppearanceTest3: ControlWidget {
    var body: some ControlWidgetConfiguration { WiFiAppearanceTest(index: 3).body }
}
struct RegisteredAppearanceTest4: ControlWidget {
    var body: some ControlWidgetConfiguration { WiFiAppearanceTest(index: 4).body }
}
struct RegisteredAppearanceTest5: ControlWidget {
    var body: some ControlWidgetConfiguration { WiFiAppearanceTest(index: 5).body }
}
struct RegisteredAppearanceTest6: ControlWidget {
    var body: some ControlWidgetConfiguration { WiFiAppearanceTest(index: 6).body }
}
struct WiFiAppearanceTestBundle: WidgetBundle {
    var body: some Widget {
        RegisteredAppearanceTest1()
        RegisteredAppearanceTest2()
        RegisteredAppearanceTest3()
        RegisteredAppearanceTest4()
        RegisteredAppearanceTest5()
        RegisteredAppearanceTest6()
    }
}

@main struct ClearControlBundle: WidgetBundle {
    var body: some Widget {
        SystemControlsA().body
        SystemControlsB().body
        WiFiAppearanceTestBundle().body
    }
}
