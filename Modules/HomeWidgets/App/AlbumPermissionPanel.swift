import SwiftUI
import Photos
import WidgetKit

struct AlbumPermissionPanel: View {
    @State private var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
        Section("Álbum de fotos") {
            Text("Agregá ClearWidget pequeño. En Editar widget, elegí Álbum y seleccioná el álbum, la rotación, el orden, la opacidad y la acción al tocar.")
            Text("Las fotos se leen localmente con PhotoKit. No se suben a servidores de ClearWidget. iOS determina el momento efectivo de la rotación.")
                .font(.caption)
            if status == .authorized {
                Text("Acceso a Fotos autorizado.")
            } else if status == .limited {
                Text("Acceso limitado. Para elegir álbumes completos, autorizá acceso completo a Fotos en Ajustes.")
            } else if status == .denied || status == .restricted {
                Text("Sin acceso a Fotos. Revisá el permiso de ClearWidget en Ajustes.")
            }
            Button(status == .notDetermined ? "Permitir acceso a Fotos" : "Comprobar permiso de Fotos") {
                Task { @MainActor in
                    if status == .notDetermined {
                        status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
                    } else {
                        status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
                    }
                    WidgetCenter.shared.invalidateConfigurationRecommendations()
                    WidgetCenter.shared.reloadAllTimelines()
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { status = PHPhotoLibrary.authorizationStatus(for: .readWrite) }
        }
    }
}
