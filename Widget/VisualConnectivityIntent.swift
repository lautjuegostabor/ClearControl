import Foundation
import AppIntents
import WidgetKit

// Both the provider and intent belong exclusively to the widget extension.
// No additional signing entitlement or app group is necessary.
enum VisualStateStore {
    static func key(_ setting: String) -> String { "clearcontrol.visual.v1." + setting }
    static func value(_ setting: String) -> Bool { UserDefaults.standard.bool(forKey: key(setting)) }
    static func set(_ value: Bool, for setting: String) { UserDefaults.standard.set(value, forKey: key(setting)) }
}

struct VisualStateProvider: ControlValueProvider {
    let setting: String
    var previewValue: Bool { true }
    func currentValue() async throws -> Bool { VisualStateStore.value(setting) }
}

struct VisualConnectivityIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Alternar control personalizado"
    static var isDiscoverable = false
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Ajuste") var setting: String
    @Parameter(title: "Activado") var value: Bool
    init() {}
    init(setting: String) { self.setting = setting }
    @MainActor
    func perform() async throws -> some IntentResult {
        guard ["wifi", "datos", "bluetooth"].contains(setting),
              let adjustment = ConnectivitySetting(rawValue: setting) else { throw BridgeError.invalidSetting }
        // Preserve the notification payload and complete cleanup implementation
        // from v0.2.1. Store only after the request was accepted by iOS.
        try await ConnectivityBridge.send(setting)
        VisualStateStore.set(value, for: setting)
        ControlCenter.shared.reloadControls(ofKind: adjustment.controlKind)
        return .result()
    }
}
