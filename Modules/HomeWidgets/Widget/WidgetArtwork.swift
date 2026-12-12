import Foundation

/// The widget extension owns the original artwork. Its containing app can
/// render illustrative previews from those same bundled resources.
enum WidgetArtwork {
    static let bundle: Bundle = {
        #if GRIMOIRE_HOST
        if let url = Bundle.main.builtInPlugInsURL?.appendingPathComponent("GrimoireWidgetsExtension.appex"),
           let resources = Bundle(url: url) { return resources }
        #endif
        return .main
    }()
}
