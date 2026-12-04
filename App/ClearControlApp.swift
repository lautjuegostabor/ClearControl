import SwiftUI
import UserNotifications
import WidgetKit

@main struct ClearControlApp: App {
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
                    Text("Para los códigos lector_qr y qr: Abrir app → Lector de códigos, o Escanear código QR/de barras. Para chatgpt: Abrir app → ChatGPT. Para brillo_min: Ajustar brillo al 0 %.")
                    Text("Rotar pantalla: permitir rotación al activar; bloqueo de orientación al desactivar. AirDrop: Todos durante 10 minutos / Recepción desactivada.")
                    Text("Al final de la automatización, opcional: Finalizar solicitud ClearControl con el mensaje y el subtítulo de la notificación de entrada.")
                }
                Section("Batería") {
                    Text("Creá dos automatizaciones Cargador: conectado y desconectado. En ambas: ejecutar inmediatamente → Actualizar icono de batería ClearControl. Sin temporizadores ni notificaciones adicionales.")
                    Text("Si el sistema no permite leer el estado de carga en la extensión o no recarga el control, la variante verde puede no aparecer. El modo de bajo consumo se consulta directamente.")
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
            if phase == .active { ControlCenter.shared.reloadAllControls() }
        }
    }
}
