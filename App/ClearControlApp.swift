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
                    Text("Podés conservar tus filtros actuales y añadir la confirmación al final. O crear una sola automatización de notificaciones de ClearControl, filtrada por título ClearControl, con condiciones según el mensaje. No dejes ambas activas para el mismo ajuste.")
                    ForEach(["bluetooth", "avion", "linterna", "orientacion", "hotspot"], id: \.self) { token in
                        Text(token + " — Alternar")
                    }
                    Text("Ahorro: ahorro_on activa y ahorro_off desactiva. Configurá filtros separados o una condición por contenido.")
                    Text("Opcionalmente, al final, añadí Finalizar solicitud ClearControl: Código del ajuste = Mensaje de la notificación de entrada; Identificador = Subtítulo de esa misma notificación. Activá ejecutar inmediatamente y desactivá avisar al ejecutar.")
                }
                Section("Prueba de color") {
                    Text("Añadí A, B y C del Centro de control. Comparten un estado de prueba: al pulsar cualquiera deberían cambiar los tres. No modifican el Wi-Fi ni disparan notificaciones.")
                    Text("A: acento global naranja. B: imagen azul/rosa con círculo propio. C: botón verde/violeta. Compará con Wi-Fi dinámico, que conserva su tinte azul explícito.")
                }
                Section("Diagnóstico") {
                    Text("ClearControl intenta eliminar su aviso automáticamente tras 2,5 segundos, sin configurar otra acción. La confirmación de Atajos es opcional. iOS puede interrumpir la limpieza; los avisos de Atajos no pertenecen a ClearControl.")
                    Button("Limpiar avisos de ClearControl") {
                        Task { await ConnectivityBridge.clearDeliveredRequests(); status = "Limpieza solicitada" }
                    }
                    Button("Probar solicitud Wi-Fi") { send("wifi") }
                    Button("Probar solicitud datos móviles") { send("datos") }
                    Button("Actualizar controles") { ControlCenter.shared.reloadAllControls() }
                    Text("Wi-Fi: botón original. Wi-Fi dinámico: prueba independiente con dos iconos. Al ensanchar el control se puede leer su última etapa: Sin ejecutar, Intent iniciado, Error de envío o Activado/Apagado · enviado. El estado es visual, no confirma el cambio real de iOS.")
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
