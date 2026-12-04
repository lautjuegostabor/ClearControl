import SwiftUI
import UIKit

@_silgen_name("cc_candidate_wifi") private func candidateWiFi() -> Int32
@_silgen_name("cc_candidate_whitepoint") private func candidateWhitePoint() -> Int32
@_silgen_name("cc_candidate_hotspot") private func candidateHotspot() -> Int32
@_silgen_name("cc_candidate_data") private func candidateData() -> Int32
@_silgen_name("cc_candidate_airdrop") private func candidateAirDrop() -> Int32

@MainActor struct GlobalDiagnosticView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var report = ""
    @State private var busy = false
    @State private var copied = false
    @ObservedObject private var signing = ClearSign.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Diagnóstico.").font(.system(size: 36, weight: .bold)).accessibilityAddTraits(.isHeader)
                Text("Consulta de solo lectura. Los valores candidatos no cambian los iconos. El diagnóstico ampliado usa el emparejamiento existente si LocalDevVPN está conectada.").font(.subheadline).foregroundStyle(.secondary)
                Button { start(extended: false) } label: {
                    Label("Consultar y actualizar", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(.borderedProminent).disabled(busy)
                Button { start(extended: true) } label: {
                    Label("Diagnóstico ampliado", systemImage: "stethoscope")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(.bordered).disabled(busy || signing.running || signing.setupActive)
                if busy { ProgressView("Consultando…") }
                if !report.isEmpty {
                    Text(report).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
                    Button(copied ? "Copiado" : "Copiar informe") {
                        UIPasteboard.general.string = report
                        copied = true
                    }.buttonStyle(.bordered).disabled(busy)
                }
            }.padding(20)
        }.navigationBarTitleDisplayMode(.inline)
        .task { if report.isEmpty, let last = GlobalStateStore.latest { report = last.text } }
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
                let local = await Task.detached(priority: .utility) {
                    func val(_ n: Int32) -> String { n == -1 ? "sin lectura" : String(n) }
                    return [
                        "WFClient.powered: " + val(candidateWiFi()),
                        "AXSettings.reduceWhitePointEnabled: " + val(candidateWhitePoint()),
                        "CoreTelephony disponibilidad (no interruptor): " + val(candidateData()),
                        "CTTetheringStatus.asserted: " + val(candidateHotspot()),
                        "DiscoverableMode: " + val(candidateAirDrop())
                    ].joined(separator: "\n")
                }.value
                report += "\n\nCandidatos no verificados:\n" + local
                let remote = await PairingStateDiagnostic.run()
                report += "\n\nRSD (lecturas experimentales, sin aplicación):\n" + remote
            }
        }
    }
}
