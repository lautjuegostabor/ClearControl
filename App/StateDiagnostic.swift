import SwiftUI
import UIKit
import CoreBluetooth
import AVFoundation

@_silgen_name("cc_diagnostic_local_ringer") private func localRinger(_ output: UnsafeMutablePointer<UInt64>) -> Int32
@_silgen_name("cc_diagnostic_airplane") private func localAirplane() -> Int32

private final class BluetoothProbe: NSObject, CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {}
}
@MainActor struct StateDiagnosticView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var running = false
    @State private var report = ""
    @State private var copied = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Diagnóstico de estados").font(.title.bold())
                Text("状態診断").foregroundStyle(.secondary)
                Text("Prueba de solo lectura. No cambia ajustes, iconos ni automatizaciones. Para la parte remota, dejá LocalDevVPN conectada antes de ejecutar. Puede solicitar permiso de Bluetooth.").font(.subheadline)
                Button {
                    running = true
                    copied = false
                    report = "Consultando…"
                    Task { @MainActor in
                        defer { running = false }
                        await run()
                    }
                } label: {
                    HStack { if running { ProgressView() }; Text(running ? "Consultando…" : "Consultar estados") }
                }.buttonStyle(.borderedProminent).disabled(running)
                if !report.isEmpty {
                    Text(report).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
                    Button(copied ? "Copiado" : "Copiar informe") {
                        UIPasteboard.general.string = report
                        copied = true
                    }.buttonStyle(.bordered).disabled(running)
                }
            }.padding(20)
        }.navigationBarTitleDisplayMode(.inline)
    }
    private func run() async {
        let at = ISO8601DateFormatter().string(from: Date())
        let style = colorScheme == .dark ? "oscuro" : "claro"
        let low = ProcessInfo.processInfo.isLowPowerModeEnabled
        let device = UIDevice.current
        let previous = device.isBatteryMonitoringEnabled
        device.isBatteryMonitoringEnabled = true
        var state = device.batteryState
        for _ in 0..<4 where state == .unknown {
            try? await Task.sleep(nanoseconds: 100_000_000)
            state = device.batteryState
        }
        device.isBatteryMonitoringEnabled = previous
        let charge: String
        switch state { case .charging,.full: charge = "conectado"; case .unplugged: charge = "desconectado"; default: charge = "sin lectura" }
        let delegate = BluetoothProbe()
        let manager = CBCentralManager(delegate: delegate, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
        for _ in 0..<20 {
            if manager.state != .unknown && manager.state != .resetting { break }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        let bluetooth: String
        switch manager.state {
        case .poweredOn: bluetooth = "adaptador activo"
        case .poweredOff: bluetooth = "adaptador inactivo"
        case .unauthorized: bluetooth = "sin permiso"
        default: bluetooth = "sin lectura (\(manager.state.rawValue))"
        }
        // Keep the delegate alive through the state read; no scan or connection.
        withExtendedLifetime(delegate) {}
        let torch = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        let flash = torch.flatMap { $0.hasTorch ? ($0.isTorchActive ? "activo" : "inactivo") : nil } ?? "sin lectura"
        var raw: UInt64 = 0
        let notifyStatus = localRinger(&raw)
        let localMute = notifyStatus == 0 ? "valor bruto \(raw), semántica pendiente" : "sin lectura (status \(notifyStatus))"
        let airplaneRaw = localAirplane()
        let airplane = airplaneRaw == 0 ? "candidato apagado" : airplaneRaw == 1 ? "candidato encendido" : "sin lectura"
        let remote = await PairingStateDiagnostic.run()
        let decoded = (try? JSONSerialization.jsonObject(with: Data(remote.utf8))) as? [String:Any] ?? [:]
        func result(_ key:String) -> String {
            guard let row = decoded[key] as? [String:Any], let status = row["status"] as? String else { return "sin lectura remota" }
            if let value = row["value"] as? Bool { return "\(status): \(value ? "activo" : "inactivo")" }
            if let raw = row["raw"] as? String { return "\(status): \(raw)" }
            return status
        }
        let connection = decoded["connection"] as? String ?? "respuesta inválida"
        report = [
            "ClearControl diagnóstico · \(at)",
            "iOS \(UIDevice.current.systemVersion)",
            "1 Modo avión: AppSupport \(airplane); CoreDevice \(result("airplane"))",
            "2 AirDrop: sin lector acreditado",
            "3 Wi-Fi: sin lector acreditado (no inferir por conexión)",
            "4 Datos móviles: sin lector integrado",
            "5 Bluetooth: CoreBluetooth \(bluetooth)",
            "6 Compartir internet: sin lector acreditado",
            "7 VPN: sin lector integrado",
            "8 Linterna: AVCaptureDevice \(flash) (candidato, contrastar con linterna nativa)",
            "9 Bloquear rotación: CoreDevice \(result("rotation"))",
            "10 Ahorro de batería: ProcessInfo \(low ? "activo" : "inactivo")",
            "   Cargador: UIDevice \(charge)",
            "11 Luz nocturna: sin lector acreditado",
            "12 Bajar brillo: sin lector acreditado",
            "13 Modo oscuro: apariencia efectiva de la app \(style)",
            "14 Modo de Volumen: Darwin \(localMute); RSD \(result("ringer"))",
            "15 No molestar: sin lector integrado",
            "Conexión remota: \(connection)",
            "Sin escritura de estados. Los candidatos no equivalen a confirmación."
        ].joined(separator:"\n")
    }
}
