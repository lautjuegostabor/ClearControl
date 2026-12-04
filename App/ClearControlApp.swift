import SwiftUI
import UserNotifications
import WidgetKit

@main @MainActor struct ClearControlApp: App {
    init() { ClearSignSetup.purgeAbandonedSetup(); ClearSign.shared.register() }
    var body: some Scene { WindowGroup { SetupView() } }
}
struct SetupView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var status = "Sin comprobar"
    var body: some View {
        NavigationStack {
            List {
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
}
