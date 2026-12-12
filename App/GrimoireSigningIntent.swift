import AppIntents
import Foundation
import UserNotifications
import UIKit

/// Invoked by the user's existing notification automation after connecting
/// the explicitly selected development VPN. The host owns the signing vault.
struct RenewGrimoireSigningIntent: AppIntent {
    static var title: LocalizedStringResource = "Renovar perfiles de Grimoire"
    static var description = IntentDescription("Renueva y comprueba los tres perfiles de esta instalación. Conectá previamente la VPN de desarrollo.")
    static var openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard Bundle.main.bundleURL.pathExtension == "app" else { throw RenewalIntentError("La firma debe ejecutarse en Grimoire.") }
        let signing = GrimoireSigning.shared
        guard !signing.running, !signing.setupActive else { throw RenewalIntentError("La firma está ocupada.") }
        signing.update()
        guard signing.configured else { throw RenewalIntentError("Configurá primero la firma de Grimoire.") }
        // Request the system's bounded background allowance. Expiration is
        // cancellation, not evidence that renewal succeeded.
        let work = Task { @MainActor in await signing.renew() }
        let background = UIApplication.shared.beginBackgroundTask(withName: "Grimoire · Firma") {
            work.cancel()
            Task { @MainActor in signing.cancelCurrentRenewal() }
        }
        defer { if background != .invalid { UIApplication.shared.endBackgroundTask(background) } }
        let success = await work.value
        let message = signing.status
        let content = UNMutableNotificationContent()
        content.title = "Grimoire · Firma"
        content.body = message
        content.sound = nil
        // This is a result notification, not an action request.
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: "grimoire.signing.result." + UUID().uuidString.lowercased(),
            content: content, trigger: nil))
        guard success else { throw RenewalIntentError(message) }
        return .result(value: message)
    }
}
private struct RenewalIntentError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
