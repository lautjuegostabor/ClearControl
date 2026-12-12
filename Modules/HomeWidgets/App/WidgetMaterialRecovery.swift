import Foundation
import WidgetKit
import os

/// Recover the installed extension's descriptors once per app build, independent
/// of the retired global appearance selector. Keep all configured instances,
/// kinds and layouts. No control state or signing changes.
@MainActor enum WidgetMaterialRecovery {
    private static let attemptedKey = "grimoire.widgets.materialRecovery.requested.v1"
    private static let log = Logger(subsystem: "com.grimoire.app", category: "widget-material-recovery")
    static func requestAfterUpdate() {
        let info = Bundle.main.infoDictionary ?? [:]
        guard let version = info["CFBundleShortVersionString"] as? String,
              let build = info["CFBundleVersion"] as? String else { return }
        let revision = version + "-" + build
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: attemptedKey) != revision else { return }
        // Mark an attempt, not successful material delivery. Never loop on failure.
        defaults.set(revision, forKey: attemptedKey)
        WidgetCenter.shared.invalidateConfigurationRecommendations()
        GWReloadOwnDescriptors(-1) { message in
            Task { @MainActor in
                log.notice("Descriptor reload: \(message, privacy: .public)")
                // Request only the three affected variants' timelines, including
                // the timeout/unsupported case. Leave Hello and controls alone.
                for kind in [WidgetPreviewKind.albumGlass, .albumGlassOval, .infoGlass] {
                    WidgetCenter.shared.reloadTimelines(ofKind: kind.rawValue)
                }
            }
        }
    }
}
