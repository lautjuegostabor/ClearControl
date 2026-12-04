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
    let appearance: AppearanceMode
}
struct NativeValueProvider: ControlValueProvider {
    let id: String
    var previewValue: ControlSnapshot { .init(enabled: false, charging: false, appearance: .pastel) }
    func currentValue() async throws -> ControlSnapshot {
        let charging = id == "ahorro" ? await BatteryEventState.current() : false
        let appearance = await AppearancePreference.current()
        return .init(enabled: ControlState.read(id), charging: charging, appearance: appearance)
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
        // While charging the battery symbol remains visually active; the action still toggles real low-power mode.
        let requested = id == "ahorro" ? !ProcessInfo.processInfo.isLowPowerModeEnabled : value
        try await ConnectivityBridge.send(spec.request(requested)) { ControlState.write(id, requested) }
        return .result()
    }
}

private enum ControlPalette {
    static let blue = Color(red: 0.45, green: 0.66, blue: 0.85)
    static let green = Color(red: 0.45, green: 0.73, blue: 0.62)
    static let red = Color(red: 0.79, green: 0.49, blue: 0.52)
    static let yellow = Color(red: 0.80, green: 0.69, blue: 0.42)
    static func tint(_ id: String, charging: Bool, appearance: AppearanceMode) -> Color {
        if appearance == .black { return .black }
        if id == "ahorro" && charging { return green }
        switch id {
        case "wifi": return .black
        case "airdrop", "bluetooth", "vpn", "linterna": return blue
        case "datos", "hotspot": return green
        case "rotacion", "grabacion", "silencio", "no_molestar": return red
        case "ahorro", "punto_blanco": return yellow
        default: return .black
        }
    }
}

@MainActor
private struct NativeToggle {
    let id: String
    var body: some ControlWidgetConfiguration {
        let spec = ControlSpec.spec(id)
        return StaticControlConfiguration(kind: spec.kind, provider: NativeValueProvider(id: id)) { snapshot in
            ControlWidgetToggle(LocalizedStringResource(stringLiteral: spec.name), isOn: snapshot.enabled || (id == "ahorro" && snapshot.charging), action: NativeToggleIntent(id: id)) { enabled in
                Label {
                    Text(snapshot.charging && id == "ahorro" ? "Cargando" : (enabled ? "Activado" : "Desactivado"))
                } icon: {
                    Image(snapshot.charging && id == "ahorro" ? "cc_ahorro_charging" : (enabled ? (spec.on ?? spec.off) : spec.off))
                        .renderingMode(.original)
                        .symbolRenderingMode(.multicolor)
                }
            }.tint(ControlPalette.tint(id, charging: snapshot.charging, appearance: snapshot.appearance))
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

// Stable kind independent of the existing automation catalog.
struct RefreshAllControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.refresh.all.v1") {
            ControlWidgetButton(action: RefreshAllControlsIntent()) {
                Label("Actualizar", systemImage: "arrow.clockwise")
            }
        }
        .displayName("Actualizar controles")
        .description("Recarga ClearControl y consulta la batería si iOS proporciona una lectura válida.")
    }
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

@main struct ClearControlBundle: WidgetBundle {
    var body: some Widget {
        SystemControlsA().body
        SystemControlsB().body
        RefreshAllControl()
    }
}
