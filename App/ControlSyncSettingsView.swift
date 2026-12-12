import SwiftUI
import UIKit

@MainActor struct ControlSyncSettingsView: View {
    @State private var preferences = RefreshPreferences.saved
    @State private var settingsBusy = false
    @State private var settingsStatus = ""
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                    Text("Silencio").font(.headline)
                    Text(preferences.zeroIsSilent == nil ? "Calibración pendiente. Indicá cómo está el interruptor nativo ahora." : "Calibración guardada. Podés repetirla si fuera necesario.").font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Button { calibrate(true) } label: { PlumpyLabel("Está en silencio", icon: "bell.slash") }.buttonStyle(.bordered)
                        Button { calibrate(false) } label: { PlumpyLabel("Está con sonido", icon: "bell") }.buttonStyle(.bordered)
                    }.disabled(settingsBusy)
                    Divider()
                    Text("Lecturas mediante Atajos").font(.headline)
                    Toggle("Consultar también Atajos", isOn: Binding(get: { preferences.externalQueries }, set: { value in
                        var next = preferences; next.externalQueries = value; save(next)
                    })).disabled(settingsBusy)
                    Text("Opcional. Configurá una sola automatización de notificación de Grimoire, mensaje actualizar_estados, con ejecución inmediata. Consultá Obtener VPN actual (excluí LocalDevVPN), Obtener concentración actual (compará No molestar), Obtener detalles del dispositivo (apariencia actual, compará con oscuro) y, si ya disponés de un lector fiable, datos móviles. Al final usá Registrar estados consultados Grimoire, con el subtítulo de la notificación como identificador y los booleanos obtenidos. Dejá vacía toda lectura no disponible. No agregues acciones que cambien ajustes.").font(.caption).foregroundStyle(.secondary)
                    Text("Para actualizar No molestar al cambiarlo desde Ajustes, creá dos automatizaciones personales del enfoque No molestar. En Al activar, ejecutá Registrar cambio de No molestar en Grimoire con Sí. En Al desactivar, usá la misma acción con No. Elegí ejecución inmediata en ambas.").font(.caption).foregroundStyle(.secondary)
                    if !settingsStatus.isEmpty { Text(settingsStatus).font(.caption).foregroundStyle(.secondary) }
                }.padding(16).background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
                .padding(20)
        }
        .navigationTitle("Sincronización")
        .navigationBarTitleDisplayMode(.inline)
    }
    private func calibrate(_ silent: Bool) {
        guard let raw = LocalStateReaders.ringerRaw() else { settingsStatus = "No se pudo leer el estado bruto."; return }
        var next = preferences
        next.zeroIsSilent = raw == 0 ? silent : !silent
        save(next)
    }
    private func save(_ next: RefreshConfiguration) {
        guard !settingsBusy else { return }
        settingsBusy = true
        Task { @MainActor in
            defer { settingsBusy = false }
            do {
                try await RefreshPreferences.publish(next)
                preferences = RefreshPreferences.saved
                settingsStatus = "Configuración enviada; la extensión la aplica al recargar."
            } catch { settingsStatus = error.localizedDescription }
        }
    }

}
