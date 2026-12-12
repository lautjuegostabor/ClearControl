import SwiftUI
import UIKit
import WidgetKit
import CoreLocation
import EventKit
import Photos
import UserNotifications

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

/// On demand only. Collects observations without publishing a state snapshot,
/// changing settings, refreshing widgets or starting a signing renewal.
@MainActor struct GrimoireDiagnosticView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var report = ""
    @State private var busy = false
    @State private var copied = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Diagnóstico integral.").font(.system(size: 34, weight: .bold)).accessibilityAddTraits(.isHeader)
                Text("Consulta bajo demanda. No cambia ajustes, no renueva perfiles y no actualiza iconos. Las lecturas no verificadas permanecen como tales.").font(.subheadline).foregroundStyle(.secondary)
                Button(action: start) {
                    PlumpyLabel("Ejecutar diagnóstico", icon: "stethoscope")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(.borderedProminent).disabled(busy)
                if busy { ProgressView("Consultando…") }
                if !report.isEmpty {
                    Text(report).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
                    Link("Consultar comprobantes directamente en Atajos", destination: URL(string: "shortcuts://")!)
                        .font(.footnote)
                    Button {
                        UIPasteboard.general.string = report
                        copied = true
                    } label: {
                        PlumpyLabel(copied ? "Copiado" : "Copiar informe", icon: copied ? "checkmark" : "doc.on.doc")
                    }.buttonStyle(.bordered).disabled(busy)
                }
            }.padding(20)
        }.navigationBarTitleDisplayMode(.inline)
    }

    private func start() {
        guard !busy else { return }
        busy = true; copied = false; report = ""
        Task { @MainActor in
            defer { busy = false }
            let info = Bundle.main.infoDictionary ?? [:]
            let version = info["CFBundleShortVersionString"] as? String ?? "?"
            let build = info["CFBundleVersion"] as? String ?? "?"
            let state = await LocalStateReaders.collect(style: colorScheme == .dark ? .dark : .light,
                allowBluetoothPrompt: false, origin: "diagnóstico de solo lectura", zeroIsSilent: RefreshPreferences.saved.zeroIsSilent)
            let notifications = await UNUserNotificationCenter.current().notificationSettings()
            let signing = GrimoireSigning.shared
            let expiry = signing.expiry?.formatted(date: .abbreviated, time: .shortened) ?? "no disponible"
            let installed = await Self.installedWidgets()
            let delivery = (try? WidgetAppearancePreference.delivery()).map { String(describing: $0) } ?? "no disponible"
            report = "Grimoire \(version) · build \(build) · iOS \(UIDevice.current.systemVersion)\n"
                + "\nControles (lecturas locales, sin aplicar):\n" + state.text
                + "\n\nWidgets añadidos:\n" + installed
                + "\nApariencia: " + WidgetAppearancePreference.current().label + " · entrega: " + delivery
                + "\n" + WidgetAppearancePreference.transportStatus()
                + "\nMaterial por variante (antes → salida de la extensión; no prueba de composición):\n" + FixedMaterialReceipt.report()
                + "\nClima y actividad (comprobantes de WidgetKit):\n" + ShortcutBridge.receiptReport()
                + "\n" + Self.permissions(notifications.authorizationStatus)
                + "\n\nFirma: " + (signing.configured ? "sesión configurada" : "sin configurar")
                + "\nVencimiento conocido: " + expiry + "\n" + signing.status
            async let wifi = CandidateProbe.run("WFClient.powered", candidateWiFi)
            async let white = CandidateProbe.run("AXSettings.reduceWhitePointEnabled", candidateWhitePoint)
            async let data = CandidateProbe.run("CoreTelephony disponibilidad (no interruptor)", candidateData)
            async let hotspot = CandidateProbe.run("CTTetheringStatus.asserted", candidateHotspot)
            async let drop = CandidateProbe.run("DiscoverableMode", candidateAirDrop)
            async let night = CandidateProbe.run("CBBlueLightClient", candidateNightShift)
            let candidates = await [wifi, white, data, hotspot, drop, night].joined(separator: "\n")
            report += "\n\nCandidatos no verificados (sin aplicar):\n" + candidates
            if !signing.running && !signing.setupActive && signing.configured {
                report += "\n\nConexión local y lecturas RSD (sin renovación):\n" + (await PairingStateDiagnostic.run())
            } else {
                report += "\n\nConexión local: no consultada (firma ocupada o no configurada)."
            }
        }
    }

    private static func installedWidgets() async -> String {
        await withCheckedContinuation { continuation in
            let gate = ProbeCompletion(continuation)
            WidgetCenter.shared.getCurrentConfigurations { result in
                switch result {
                case .success(let widgets):
                    let lines = widgets.map { "\($0.kind) · \(String(describing: $0.family))" }.sorted()
                    gate.finish(lines.isEmpty ? "Ningún widget añadido" : lines.joined(separator: "\n"))
                case .failure(let error): gate.finish("No disponible: " + error.localizedDescription)
                }
            }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 4) {
                gate.finish("Consulta de WidgetKit sin respuesta")
            }
        }
    }

    private static func permissions(_ notifications: UNAuthorizationStatus) -> String {
        let location = CLLocationManager().authorizationStatus
        let photos = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        let calendar = EKEventStore.authorizationStatus(for: .event)
        return "Permisos (valores de iOS): notificaciones=\(notifications.rawValue), ubicación=\(location.rawValue), fotos=\(photos.rawValue), calendario=\(calendar.rawValue)"
    }
}
