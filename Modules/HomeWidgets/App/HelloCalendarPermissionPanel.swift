import SwiftUI
import WidgetKit
import EventKit
import UIKit

struct HelloCalendarPermissionPanel: View {
    @State private var store = EKEventStore()
    @State private var status = EKEventStore.authorizationStatus(for: .event)
    @State private var message = ""
    @Environment(\.scenePhase) private var scenePhase
    private func refresh() {
        for kind in HelloEventPolicy.kinds { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
    }
    var body: some View {
        Section("Calendario · Hello") {
            Text("El widget muestra tu próximo evento. Los eventos se consultan en el dispositivo, sin servidores ni atajos.")
            Text(status == .fullAccess ? "Acceso completo autorizado." : "Se necesita acceso completo al calendario para leer eventos.")
                .font(.caption)
            Button(status == .fullAccess ? "Actualizar eventos" : "Permitir acceso al calendario") {
                Task { @MainActor in
                    if status == .fullAccess { refresh(); return }
                    if status == .denied || status == .restricted {
                        if let url = URL(string: UIApplication.openSettingsURLString) { await UIApplication.shared.open(url) }
                        return
                    }
                    do {
                        _ = try await store.requestFullAccessToEvents()
                        message = ""
                    } catch { message = error.localizedDescription }
                    status = EKEventStore.authorizationStatus(for: .event)
                    refresh()
                }
            }
            if !message.isEmpty { Text(message).font(.caption) }
            Link("Iconos Plumpy de Icons8", destination: URL(string: "https://icons8.com")!)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                status = EKEventStore.authorizationStatus(for: .event)
                if status == .fullAccess { refresh() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in
            if status == .fullAccess { refresh() }
        }
    }
}
