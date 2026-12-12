import AppIntents
import Foundation
import UserNotifications
import UIKit

/// A one-shot action, not a toggle. The automation first connects the
/// selected development VPN. Only the host can access its signing vault.
struct RenewGrimoireSigningIntent: AppIntent {
    static var title: LocalizedStringResource = "Renovar perfiles de Grimoire"
    static var description = IntentDescription("Renueva y verifica los tres perfiles. Deja el resultado en el Centro de notificaciones.")
    static var openAppWhenRun = false
    @MainActor private static var actionInProgress = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            throw RenewalIntentError("La firma debe ejecutarse en Grimoire.")
        }
        let signing = GrimoireSigning.shared
        // A duplicate tap must not overwrite the result of the ongoing run.
        guard !Self.actionInProgress, !signing.running, !signing.setupActive else {
            throw RenewalIntentError("Ya hay una operación de firma en curso.")
        }
        Self.actionInProgress = true
        defer { Self.actionInProgress = false }
        signing.update()
        guard signing.configured else {
            let message = "Configurá primero la firma de Grimoire."
            await RenewalResultNotification.publish(success: false, message: message)
            throw RenewalIntentError(message)
        }

        // iOS grants only a bounded background allowance. Cancellation must
        // not be interpreted as successful renewal.
        let work = Task { @MainActor in
            guard !Task.isCancelled else { return false }
            return await signing.renew()
        }
        let background = UIApplication.shared.beginBackgroundTask(withName: "Grimoire · Firma") {
            work.cancel()
            Task { @MainActor in signing.cancelCurrentRenewal() }
        }
        defer { if background != .invalid { UIApplication.shared.endBackgroundTask(background) } }
        let success = await withTaskCancellationHandler(operation: {
            await work.value
        }, onCancel: {
            work.cancel()
            Task { @MainActor in signing.cancelCurrentRenewal() }
        })
        let message: String
        if success, let expiry = signing.expiry {
            message = "Tres perfiles renovados y verificados. Vencimiento: " + expiry.formatted(date: .abbreviated, time: .shortened) + "."
        } else {
            message = work.isCancelled ? "iOS interrumpió la renovación. Comprobá el estado en Firma." : signing.status
        }
        await RenewalResultNotification.publish(success: success, message: message)
        guard success else { throw RenewalIntentError(message) }
        return .result(value: message)
    }
}

/// Persistent latest result. Distinct from action requests, so routine
/// acknowledgement/cleanup cannot delete it or trigger the automation again.
enum RenewalResultNotification {
    static let identifier = "grimoire.signing.result.latest"
    static let title = "Grimoire · Firma"

    @MainActor static func publish(success: Bool, message: String) async {
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = title
        content.subtitle = success ? "Firma renovada" : "Renovación no confirmada"
        content.body = message
        content.sound = nil
        content.interruptionLevel = .passive
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
        do {
            try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
        } catch {
            // The signing result stays available in the app even when iOS
            // rejects delivery. Do not undo a verified renewal.
            NSLog("Grimoire: no se pudo entregar el resultado de firma.")
        }
    }
}

private struct RenewalIntentError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
