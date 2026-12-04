import SwiftUI
import UserNotifications
import WidgetKit

// Foreground delivery must reach Notification Center too; keep all other
// foreground notifications at their existing default presentation behavior.
private final class AppearanceNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = AppearanceNotificationDelegate()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        let request = notification.request
        if request.identifier.hasPrefix("clearcontrol.appearance.") && request.content.title == "ClearControl apariencia" {
            return [.list]
        }
        return []
    }
}

@main @MainActor struct ClearControlApp: App {
    init() {
        UNUserNotificationCenter.current().delegate = AppearanceNotificationDelegate.shared
        ClearSignSetup.purgeAbandonedSetup()
        ClearSign.shared.register()
    }
    var body: some Scene { WindowGroup { SetupView() } }
}
@MainActor
struct SetupView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var status = "Sin comprobar"
    @State private var appearance = AppearancePreference.saved
    @State private var appearanceBusy = false
    @State private var appearanceStatus = ""
    var body: some View {
        NavigationStack {
            List {
                Section("Apariencia") {
                    Picker("Tinte de los controles", selection: $appearance) {
                        ForEach(AppearanceMode.allCases, id: \.self) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }.pickerStyle(.segmented)
                        .disabled(appearanceBusy)
                        .onChange(of: appearance) { _, mode in
                            if mode != AppearancePreference.saved { applyAppearance(mode) }
                        }
                    Button("Reaplicar apariencia") { applyAppearance(appearance) }
                        .disabled(appearanceBusy)
                    Text("Cambia el tinte de los controles activos. Los símbolos apagados y sus tamaños no cambian.")
                        .font(.caption)
                    if !appearanceStatus.isEmpty { Text(appearanceStatus).font(.caption) }
                }
                Section("Permisos") {
                    Text(status)
                    Button("Autorizar notificaciones") {
                        Task {
                            do {
                                let ok = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
                                status = ok ? "Autorizadas" : "No autorizadas"
                            } catch { status = error.localizedDescription }
                        }
                    }
                    Text("Dejá autorizadas las notificaciones, solo Centro de notificaciones, sin tiras, pantalla bloqueada ni sonidos.")
                }
                Section("Controles y códigos para Atajos") {
                    Text("Conservá las automatizaciones actuales. Agregá los nuevos códigos a una sola automatización por notificación o a filtros separados, sin duplicar acciones. Los códigos _on y _off requieren acciones explícitas de activar y desactivar.")
                    ForEach(ControlSpec.all) { spec in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(spec.name).font(.headline)
                            Text(spec.id == "grabacion" ? "No disponible: usá el control de iOS." : spec.requestTokens.joined(separator: " / ")).font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                    }
                    Text("Para los códigos lector_qr y qr: Abrir app → Lector de códigos, o Escanear código QR/de barras. Para silencio_on/off: Establecer modo silencio (no Ajustar volumen). Para chatgpt: Abrir app → ChatGPT. Para brillo_min: Ajustar brillo al 0 %.")
                    Text("Bloquear rotación: conserva la acción de orientación existente en Atajos. AirDrop: Todos durante 10 minutos / Recepción desactivada.")
                    Text("Para lector_qr y qr: ejecutá Finalizar solicitud ClearControl con el mensaje y subtítulo ANTES de abrir el lector; el control devuelve inmediatamente. Para los demás códigos, la confirmación sigue siendo opcional.")
                }
                Section("Batería") {
                    Text("Creá dos automatizaciones Cargador: conectado y desconectado. En ambas: ejecutar inmediatamente → Establecer carga de batería ClearControl; Conectado = Sí o No respectivamente. El evento usa un aviso pasivo que se retira al leerlo el control.")
                    Text("El modo de bajo consumo se consulta directamente. La entrega del evento y la actualización visual dependen de iOS.")
                }
                Section("Firma automática") {
                    ClearSignSetupPanel()
                    SigningPanel()
                }
                Section("Actualización") {
                    Text("Salvo ahorro de batería, los toggles muestran la última solicitud enviada, no una confirmación del estado del sistema. iOS puede recolorear los símbolos.")
                    Button("Actualizar controles") { ControlCenter.shared.reloadAllControls() }
                    Button("Limpiar avisos de ClearControl") {
                        Task { await ConnectivityBridge.clearDeliveredRequests(); status = "Limpieza solicitada" }
                    }
                }
            }.navigationTitle("ClearControl")
        }.onChange(of: scenePhase) { _, phase in
            if phase == .active {
                ControlCenter.shared.reloadAllControls()
                ClearSign.shared.update()
                ClearSign.shared.schedule()
            }
        }
    }
    private func applyAppearance(_ mode: AppearanceMode) {
        guard !appearanceBusy else { return }
        appearanceBusy = true
        appearanceStatus = "Aplicando…"
        Task { @MainActor in
            defer { appearanceBusy = false }
            do {
                try await AppearancePreference.apply(mode)
                appearanceStatus = "Actualización solicitada a iOS."
            } catch {
                appearance = AppearancePreference.saved
                appearanceStatus = error.localizedDescription
            }
        }
    }
}
