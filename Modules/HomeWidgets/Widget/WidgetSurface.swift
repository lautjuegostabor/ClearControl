import SwiftUI
import WidgetKit
import UIKit

// Independent opt-in surface; existing kinds retain their original appearance.
enum WidgetSurface: Equatable {
    case original, crystal, blur
    // Only decorative card rasters are attenuated; never text or controls.
    var cardAlpha: Double { self == .original ? 1 : 0.70 }
}

struct WidgetSurfaceLayer: View {
    let surface: WidgetSurface
    var wide = false
    var alpha: Double = 1
    var body: some View {
        Group {
            switch surface {
            case .original:
                Color.clear
            case .crystal:
                let name = wide ? "CrystalSharedMedium" : "CrystalSharedSmall"
                if let url = Bundle.main.url(forResource: name, withExtension: "png"),
                   let image = UIImage(contentsOfFile: url.path) {
                    Image(uiImage: image)
                        .resizable()
                        .widgetAccentedRenderingMode(.fullColor)
                        .opacity(alpha)
                } else {
                    Color.clear
                }
            case .blur:
                ContainerRelativeShape()
                    .fill(.ultraThinMaterial)
                    .opacity(alpha)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
