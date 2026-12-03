import SwiftUI
import WidgetKit
import AppIntents

private let buttonKind = "com.clearcontrol.rendererprobe.button"
private let toggleKind = "com.clearcontrol.rendererprobe.toggle"
private let key = "probe.state"
private func readState() -> Bool { UserDefaults.standard.bool(forKey: key) }
@MainActor private func writeState(_ state: Bool) {
    UserDefaults.standard.set(state, forKey: key)
    ControlCenter.shared.reloadControls(ofKind: buttonKind)
    ControlCenter.shared.reloadControls(ofKind: toggleKind)
}
struct Provider: ControlValueProvider {
    var previewValue: Bool { false }
    func currentValue() async throws -> Bool { readState() }
}
struct ButtonIntent: AppIntent {
    static let title: LocalizedStringResource = "Probe button"
    static let isDiscoverable = false
    @MainActor func perform() async throws -> some IntentResult {
        writeState(!readState()); return .result()
    }
}
struct ToggleIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Probe toggle"
    static let isDiscoverable = false
    @Parameter(title: "On") var value: Bool
    @MainActor func perform() async throws -> some IntentResult {
        writeState(value); return .result()
    }
}
struct ProbeButton: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: buttonKind, provider: Provider()) { enabled in
            ControlWidgetButton(action: ButtonIntent()) {
                Label { Text(enabled ? "Probe button ON" : "Probe button OFF") } icon: {
                    Image(enabled ? "cc_wifi_plumpy_white" : "cc_wifi_plumpy_black")
                        .renderingMode(.original)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(enabled ? Color.white : Color.black,
                                         (enabled ? Color.white : Color.black).opacity(0.34902))
                }
            }
        }
        .displayName("Probe button")
    }
}
struct ProbeToggle: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: toggleKind, provider: Provider()) { enabled in
            ControlWidgetToggle("Probe toggle", isOn: enabled, action: ToggleIntent()) { on in
                Label { Text(on ? "Probe toggle ON" : "Probe toggle OFF") } icon: {
                    Image(on ? "cc_wifi_plumpy_active" : "cc_wifi_plumpy_white")
                        .renderingMode(.original)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(on ? Color.black.opacity(0.75) : Color.white,
                                         (on ? Color.black : Color.white).opacity(0.34902))
                }
            }.tint(.black)
        }
        .displayName("Probe toggle")
    }
}
@main struct ProbeBundle: WidgetBundle {
    var body: some Widget { ProbeButton(); ProbeToggle() }
}
