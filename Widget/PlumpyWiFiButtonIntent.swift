import AppIntents
import Foundation
import WidgetKit
import os

// Keep the writer and the provider in the same extension/container.
// The action does not launch the host app.
struct PlumpyWiFiButtonIntent: AppIntent {
    static let title: LocalizedStringResource = "Alternar Wi-Fi Plumpy"
    static let isDiscoverable = false
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Estado siguiente") var next: Bool

    init() {}
    init(next: Bool) { self.next = next }

    @MainActor
    func perform() async throws -> some IntentResult {
        let requested = next
        WiFiToggleState.mark("Intent iniciado")
        defer { ControlCenter.shared.reloadControls(ofKind: WiFiToggleState.kind) }
        do {
            try await ConnectivityBridge.send("wifi") {
                WiFiToggleState.set(requested)
                WiFiToggleState.mark(requested ? "Activado · enviado" : "Apagado · enviado")
                ControlCenter.shared.reloadControls(ofKind: WiFiToggleState.kind)
            }
        } catch {
            WiFiToggleState.mark("Error de envío")
            throw error
        }
        return .result()
    }
}
