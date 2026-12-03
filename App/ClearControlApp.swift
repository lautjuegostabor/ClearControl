import SwiftUI
import UserNotifications

@main struct ClearControlApp: App {
    var body: some Scene { WindowGroup { SetupView() } }
}

struct SetupView: View {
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
                }
                Section("Configuración de prueba") {
                    Text("Creá dos automatizaciones de notificación de ClearControl en Atajos. Filtrá el cuerpo por wifi o datos y añadí la acción correspondiente con la opción Alternar. Elegí ejecutar inmediatamente.")
                    Text("Añadí Wi-Fi y Datos móviles de ClearControl al Centro de control. Son botones de prueba, no indicadores del estado del sistema.")
                }
                Section("Diagnóstico") {
                    Text("Versión experimental. Comprueba si el símbolo se muestra y la automatización modifica el ajuste real sin abrir una aplicación. No se simula el estado de conectividad.")
                    Button("Probar solicitud Wi-Fi") { send("wifi") }
                    Button("Probar solicitud datos móviles") { send("datos") }
                }
            }.navigationTitle("ClearControl")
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
