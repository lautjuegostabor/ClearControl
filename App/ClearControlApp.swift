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
                    Text("Mantené las notificaciones autorizadas y solo Centro de notificaciones seleccionado. Desactivá tiras, pantalla bloqueada y sonidos.")
                }
                Section("Automatizaciones") {
                    Text("Wi-Fi y datos conservan sus filtros: wifi y datos. No es necesario recrearlas.")
                    ForEach(["bluetooth", "avion", "linterna", "orientacion", "hotspot"], id: \.self) { token in
                        Text(token + " — Alternar")
                    }
                    Text("Ahorro: ahorro_on activa y ahorro_off desactiva. Configurá filtros separados o una condición por contenido.")
                    Text("Opcional: como última acción del atajo, Finalizar solicitud ClearControl con el código correspondiente.")
                }
                Section("Diagnóstico") {
                    Text("Los avisos se eliminan por identificador tras 3 segundos. La limpieza no confirma por sí sola que Atajos haya ejecutado el ajuste.")
                    Button("Limpiar avisos de ClearControl") {
                        Task { await ConnectivityBridge.clearDeliveredRequests(); status = "Limpieza solicitada" }
                    }
                    Button("Probar solicitud Wi-Fi") { send("wifi") }
                    Button("Probar solicitud datos móviles") { send("datos") }
                    Button("Actualizar controles") { ControlCenter.shared.reloadAllControls() }
                    Text("Solo ahorro de batería consulta actualmente el estado real. Los demás son botones sin indicador de encendido.")
                }
            }.navigationTitle("ClearControl")
        }.onChange(of: scenePhase) { _, phase in
            if phase == .active { ControlCenter.shared.reloadAllControls() }
        }
    }
    private func send(_ setting: String) {
        Task {
            do {
                try await ConnectivityBridge.send(setting)
                status = "Solicitud enviada: " + setting + " (no confirma el ajuste)"
            } catch { status = error.localizedDescription }
        }
    }
}
