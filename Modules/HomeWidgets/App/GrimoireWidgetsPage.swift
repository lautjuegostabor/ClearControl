import SwiftUI
import CoreLocation
import WidgetKit
import UIKit

/// The host owns permissions and appearance selection. Widget rendering and
/// timeline providers remain isolated inside GrimoireWidgetsExtension.
@MainActor
struct GrimoireWidgetsPage: View {
    @State private var locationManager = CLLocationManager()
    @State private var locationStatus = ""
    @State private var refreshStatus = ""

    var body: some View {
        Form {
            WidgetAppearancePanel()
            AlbumPermissionPanel()
            HelloCalendarPermissionPanel()
            Section("Clima") {
                Text("Ubicación automática y temperaturas en °C. Activá el permiso para actualizar el clima cuando viajes.")
                    .font(.subheadline)
                Button("Permitir ubicación") {
                    if locationManager.authorizationStatus == .denied {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } else {
                        locationManager.requestWhenInUseAuthorization()
                        locationStatus = "Solicitud enviada al sistema."
                    }
                }
                if !locationStatus.isEmpty { Text(locationStatus).font(.caption) }
                Text("Usá las acciones de Grimoire en Atajos para enviar el clima de Apple y los datos de actividad. Open-Meteo sigue disponible como respaldo.")
                    .font(.caption)
            }
            Section("Actualizar") {
                Button("Recargar widgets") {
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
