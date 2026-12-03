import Foundation
import AppIntents
import WidgetKit

// Color-only experiment. Never sends notifications or changes a radio.
enum ColorLabState {
    static let kinds = ["com.clearcontrol.app.colorlab.accent", "com.clearcontrol.app.colorlab.original", "com.clearcontrol.app.colorlab.button"]
    private static let key = "clearcontrol.colorlab.v1.enabled"
    static var enabled: Bool { UserDefaults.standard.bool(forKey: key) }
    @MainActor static func set(_ value: Bool) {
        UserDefaults.standard.set(value, forKey: key)
        for kind in kinds { ControlCenter.shared.reloadControls(ofKind: kind) }
    }
}

struct ColorLabToggleIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Cambiar muestra de color"
    static let isDiscoverable = false
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Activado") var value: Bool
    init() {}
    @MainActor func perform() async throws -> some IntentResult {
        ColorLabState.set(value)
        return .result()
    }
}

struct ColorLabButtonIntent: AppIntent {
    static let title: LocalizedStringResource = "Alternar muestra de color"
    static let isDiscoverable = false
    static var openAppWhenRun: Bool = false
    init() {}
    @MainActor func perform() async throws -> some IntentResult {
        ColorLabState.set(!ColorLabState.enabled)
        return .result()
    }
}
