import AppIntents
import SwiftUI
import UIKit
import WidgetKit

struct RedWiFiPreviewIntent: AppIntent {
    static let title: LocalizedStringResource = "Ver muestra de Wi-Fi"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult { .result() }
}

@MainActor
private func redWiFiButton() -> some ControlWidgetTemplate {
    ControlWidgetButton(action: RedWiFiPreviewIntent()) {
        Label {
            Text("Wi-Fi rojo")
        } icon: {
            if let url = Bundle(for: RedWiFiResource.self).url(forResource: "RedWiFi", withExtension: "png"),
               let data = try? Data(contentsOf: url),
               let image = UIImage(data: data, scale: 3) {
                Image(uiImage: image).renderingMode(.original)
            } else {
                Image(systemName: "questionmark.diamond")
            }
        }
    }
}

private final class RedWiFiResource: NSObject {}

struct RedWiFiPlainControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.redwifi.plain") {
            redWiFiButton()
        }
        .displayName("Wi-Fi rojo A")
        .description("Muestra de referencia con el mismo PNG.")
    }
}

struct RedWiFiRasterControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.clearcontrol.app.redwifi.raster") {
            redWiFiButton().rasterizedImagesAllowed()
        }
        .displayName("Wi-Fi rojo B")
        .description("Muestra con imágenes rasterizadas habilitadas.")
    }
}
