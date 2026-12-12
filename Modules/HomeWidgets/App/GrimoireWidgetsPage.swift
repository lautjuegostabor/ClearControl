import SwiftUI
import WidgetKit

/// Widget design and configuration. All permission requests live in Ayuda.
@MainActor struct GrimoireWidgetsPage: View {
    @State private var refreshStatus = ""
    var body: some View {
        Form {
            WidgetAppearancePanel()
            Section("Álbum de fotos") {
                Text("Añadí un widget pequeño y elegí Álbum, su rotación, orden, opacidad y acción al tocar. Las fotos se leen localmente; iOS determina el momento efectivo de la rotación.")
            }
            Section("Calendario · Hello") {
                Text("Elegí el saludo en inglés, japonés, ambos o ninguno, y el acabado de Hello. El próximo evento se lee directamente en el dispositivo.")
            }
            Section("Clima y actividad") {
                Text("Ubicación automática y temperaturas en °C. Usá las acciones de Grimoire en Atajos para enviar el clima de Apple y los totales de actividad de una sola fuente. Elegí la fuente en Editar widget. Open-Meteo sigue disponible como respaldo.")
                Text("Los permisos se gestionan en Ayuda. El diagnóstico integral consulta los comprobantes disponibles.")
                    .font(.caption)
                Link("Abrir Atajos", destination: URL(string: "shortcuts://")!)
            }
            Section("Actualizar") {
                Button("Recargar widgets") {
                    WidgetCenter.shared.invalidateConfigurationRecommendations()
                    WidgetCenter.shared.reloadAllTimelines()
                    refreshStatus = "Recarga solicitada a iOS; no confirma que se haya actualizado la vista."
                }
                if !refreshStatus.isEmpty { Text(refreshStatus).font(.caption) }
            }
        }
        .navigationTitle("Widgets")
        .navigationBarTitleDisplayMode(.inline)
    }
}
