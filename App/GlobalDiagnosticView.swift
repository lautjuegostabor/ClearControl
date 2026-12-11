import SwiftUI
import UIKit

@_silgen_name("cc_candidate_wifi") private func candidateWiFi() -> Int32
@_silgen_name("cc_candidate_whitepoint") private func candidateWhitePoint() -> Int32
@_silgen_name("cc_candidate_hotspot") private func candidateHotspot() -> Int32
@_silgen_name("cc_candidate_data") private func candidateData() -> Int32
@_silgen_name("cc_candidate_airdrop") private func candidateAirDrop() -> Int32
@_silgen_name("cc_candidate_nightshift") private func candidateNightShift() -> Int32

private final class ProbeCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<String, Never>?
    init(_ c: CheckedContinuation<String, Never>) { continuation = c }
    func finish(_ result: String) {
        lock.lock()
        let c = continuation
        continuation = nil
        lock.unlock()
        c?.resume(returning: result)
    }
}
private final class ProbeGate: @unchecked Sendable {
    static let shared = ProbeGate()
    private let lock = NSLock()
    private var active = Set<String>()
    func enter(_ key: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return active.insert(key).inserted
    }
    func leave(_ key: String) { lock.lock(); active.remove(key); lock.unlock() }
}
private enum CandidateProbe {
    static func run(_ name: String, _ read: @escaping @Sendable () -> Int32) async -> String {
        guard ProbeGate.shared.enter(name) else { return name + ": consulta anterior sigue ocupada" }
        return await withCheckedContinuation { continuation in
            let completion = ProbeCompletion(continuation)
            DispatchQueue.global(qos: .utility).async {
                defer { ProbeGate.shared.leave(name) }
                let n = read()
                completion.finish(name + ": " + (n == -1 ? "sin lectura" : String(n)))
            }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 3) {
                completion.finish(name + ": tiempo agotado")
            }
        }
    }
}

@MainActor struct GlobalDiagnosticView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var report = ""
    @State private var busy = false
    @State private var copied = false
    @State private var preferences = RefreshPreferences.saved
    @State private var settingsBusy = false
    @State private var settingsStatus = ""
    @ObservedObject private var signing = ClearSign.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Diagnóstico.").font(.system(size: 36, weight: .bold)).accessibilityAddTraits(.isHeader)
                Text("Consulta de solo lectura. Los valores candidatos no cambian los iconos. El diagnóstico ampliado usa el emparejamiento existente si LocalDevVPN está conectada.").font(.subheadline).foregroundStyle(.secondary)
                Button { start(extended: false) } label: {
                    PlumpyLabel("Consultar y actualizar", icon: "arrow.clockwise")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(.borderedProminent).disabled(busy)
                Button { start(extended: true) } label: {
                    PlumpyLabel("Diagnóstico ampliado", icon: "stethoscope")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(.bordered).disabled(busy || signing.running || signing.setupActive)
                if busy { ProgressView("Consultando…") }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Silencio").font(.headline)
                    Text(preferences.zeroIsSilent == nil ? "Calibración pendiente. Indicá cómo está el interruptor nativo ahora." : "Calibración guardada. Podés repetirla si fuera necesario.").font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Button { calibrate(true) } label: { PlumpyLabel("Está en silencio", icon: "bell.slash") }.buttonStyle(.bordered)
                        Button { calibrate(false) } label: { PlumpyLabel("Está con sonido", icon: "bell") }.buttonStyle(.bordered)
                    }.disabled(busy || settingsBusy)
                    Divider()
                    Text("Lecturas mediante Atajos").font(.headline)
                    Toggle("Consultar también Atajos", isOn: Binding(get: { preferences.externalQueries }, set: { value in
                        var next = preferences; next.externalQueries = value; save(next)
                    })).disabled(busy || settingsBusy)
                    Text("Opcional. Configurá una sola automatización de notificación de ClearControl, mensaje actualizar_estados, con ejecución inmediata. Consultá Obtener VPN actual (excluí LocalDevVPN), Obtener concentración actual (compará No molestar), Obtener detalles del dispositivo (apariencia actual, compará con oscuro) y, si ya disponés de un lector fiable, datos móviles. Al final usá Registrar estados consultados ClearControl, con el subtítulo de la notificación como identificador y los booleanos obtenidos. Dejá vacía toda lectura no disponible. No agregues acciones que cambien ajustes.").font(.caption).foregroundStyle(.secondary)
                    Text("Para actualizar No molestar al cambiarlo desde Ajustes, creá dos automatizaciones personales del enfoque No molestar. En Al activar, ejecutá Registrar cambio de No molestar en Grimoire con Sí. En Al desactivar, usá la misma acción con No. Elegí ejecución inmediata en ambas.").font(.caption).foregroundStyle(.secondary)
                    if !settingsStatus.isEmpty { Text(settingsStatus).font(.caption).foregroundStyle(.secondary) }
                }.padding(16).background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
                if !report.isEmpty {
                    Text(report).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
                    Button {
                        UIPasteboard.general.string = report
                        copied = true
                    } label: { PlumpyLabel(copied ? "Copiado" : "Copiar informe", icon: copied ? "checkmark" : "doc.on.doc") }.buttonStyle(.bordered).disabled(busy)
                }
            }.padding(20)
        }.navigationBarTitleDisplayMode(.inline)
        .task { if report.isEmpty, let last = GlobalStateStore.latest { report = last.text } }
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
    private func start(extended: Bool) {
        guard !busy else { return }
        busy = true; copied = false; report = ""
        Task { @MainActor in
            defer { busy = false }
            do {
                let result = try await GlobalStateStore.run(style: colorScheme == .dark ? .dark : .light, diagnostic: true)
                report = result.text + "\nRecarga solicitada; entrega a la extensión por confirmar."
            } catch {
                report = (GlobalStateStore.latest?.text ?? "") + "\nError de transporte: " + error.localizedDescription
            }
            if extended {
                // Read-only candidates, not automatically applied. Do synchronous IPC off main.
                async let wifi = CandidateProbe.run("WFClient.powered", candidateWiFi)
                async let white = CandidateProbe.run("AXSettings.reduceWhitePointEnabled", candidateWhitePoint)
                async let data = CandidateProbe.run("CoreTelephony disponibilidad (no interruptor)", candidateData)
                async let hotspot = CandidateProbe.run("CTTetheringStatus.asserted", candidateHotspot)
                async let drop = CandidateProbe.run("DiscoverableMode", candidateAirDrop)
                async let night = CandidateProbe.run("CBBlueLightClient (1=activo, 2=habilitado, 3=ambos)", candidateNightShift)
                let local = await [wifi, white, data, hotspot, drop, night].joined(separator: "\n")
                report += "\n\nCandidatos no verificados:\n" + local
                let remote = await PairingStateDiagnostic.run()
                report += "\n\nRSD (lecturas experimentales, sin aplicación):\n" + remote
            }
        }
    }
}
