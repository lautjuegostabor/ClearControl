import Foundation
import UIKit
import WidgetKit
import AppIntents
import UserNotifications
import CoreBluetooth
import Darwin

@_silgen_name("cc_local_airplane") private func ccAirplane() -> Int32
@_silgen_name("cc_local_ringer") private func ccRinger(_ state: UnsafeMutablePointer<UInt64>) -> Int32

struct StateObservation: Codable, Sendable {
    let id: String
    let value: Bool?
    let verified: Bool
    let source: String
    let detail: String
}
struct StateReport: Codable, Sendable {
    let started: Double
    let observations: [StateObservation]
    let origin: String
    var text: String {
        let date = ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: started))
        let rows = observations.map { row in
            let name = ControlSpec.find(row.id)?.name ?? row.id
            let value = row.value.map { $0 ? "activo" : "inactivo" } ?? "desconocido"
            return "\(name): \(value) [\(row.verified ? "lectura utilizable" : "no verificado")] · \(row.source) · \(row.detail)"
        }
        return (["ClearControl · \(date) · \(origin)"] + rows).joined(separator: "\n")
    }
}
@MainActor private final class RadioObserver: NSObject, CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {}
}

@MainActor enum LocalStateReaders {
    static func observation(_ id: String, _ value: Bool?, _ verified: Bool, _ source: String, _ detail: String) -> StateObservation {
        .init(id: id, value: value, verified: verified && value != nil, source: source, detail: detail)
    }
    private static func networkCounts() -> (wifi: Int, awdl: Int, vpn: Int, hotspot: Int)? {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let head = first else { return nil }
        defer { freeifaddrs(head) }
        var result = (wifi: 0, awdl: 0, vpn: 0, hotspot: 0)
        var cursor: UnsafeMutablePointer<ifaddrs>? = head
        while let item = cursor {
            let a = item.pointee
            let name = String(cString: a.ifa_name)
            if let addr = a.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) || addr.pointee.sa_family == UInt8(AF_INET6) {
                if name == "en0" { result.wifi += 1 }
                if name == "awdl0" { result.awdl += 1 }
                if name.hasPrefix("utun") { result.vpn += 1 }
                if name == "bridge100" { result.hotspot += 1 }
            }
            cursor = a.ifa_next
        }
        return result
    }
    static func collect(style: UIUserInterfaceStyle? = nil, allowBluetoothPrompt: Bool = false, origin: String) async -> StateReport {
        let started = Date().timeIntervalSince1970
        var rows: [StateObservation] = []
        let airplane = ccAirplane()
        rows.append(observation("avion", airplane >= 0 ? airplane == 1 : nil, true, "RadiosPreferences", airplane >= 0 ? "Validado en iOS 27.2.1 (app); acceso desde extensión pendiente." : "Sin acceso"))
        rows.append(observation("airdrop", nil, false, "Sharing", "No hay un lector acreditado de los tres modos."))
        let counts = networkCounts()
        rows.append(observation("wifi", counts.map { $0.awdl > 0 }, false, "getifaddrs", counts.map { "awdl0=\($0.awdl); en0=\($0.wifi); no distingue con certeza radio y desconexión de CC" } ?? "sin interfaces"))
        rows.append(observation("datos", nil, false, "Atajos / CoreTelephony", "La disponibilidad de red no equivale al interruptor general."))
        if CBCentralManager.authorization == .allowedAlways || (allowBluetoothPrompt && CBCentralManager.authorization == .notDetermined) {
            let observer = RadioObserver()
            let manager = CBCentralManager(delegate: observer, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
            for _ in 0..<15 {
                if manager.state != .unknown && manager.state != .resetting { break }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            let value: Bool? = manager.state == .poweredOn ? true : manager.state == .poweredOff ? false : nil
            rows.append(observation("bluetooth", value, true, "CoreBluetooth", "Estado del adaptador: \(manager.state.rawValue); no equivale siempre a conexión temporal."))
            withExtendedLifetime(observer) {}
        } else {
            rows.append(observation("bluetooth", nil, false, "CoreBluetooth", "Permiso no concedido; habilitar desde diagnóstico."))
        }
        rows.append(observation("hotspot", nil, false, "getifaddrs", counts.map { "bridge100=\($0.hotspot); no equivale a permitir conexiones." } ?? "sin interfaces"))
        rows.append(observation("vpn", nil, false, "getifaddrs / Atajos", counts.map { "utun=\($0.vpn); incluye túneles del sistema y LocalDevVPN." } ?? "sin interfaces"))
        rows.append(observation("linterna", nil, false, "AVFoundation", "Lector anterior descartado en dispositivo real."))
        rows.append(observation("rotacion", nil, false, "CoreDevice", "getDisplayInfo descartado; no girar el dispositivo."))
        rows.append(observation("ahorro", ProcessInfo.processInfo.isLowPowerModeEnabled, true, "ProcessInfo", "Bajo consumo."))
        let device = UIDevice.current
        let prior = device.isBatteryMonitoringEnabled
        device.isBatteryMonitoringEnabled = true
        var battery = device.batteryState
        for _ in 0..<3 where battery == .unknown {
            try? await Task.sleep(nanoseconds: 100_000_000)
            battery = device.batteryState
        }
        device.isBatteryMonitoringEnabled = prior
        let charging: Bool? = battery == .unknown ? nil : battery == .charging || battery == .full
        rows.append(observation("Cargador", charging, false, "UIDevice", "Conectado todavía pendiente de contrastar; se conserva el sistema actual de eventos."))
        rows.append(observation("nocturna", nil, false, "CoreBrightness", "Consulta segura del estado binario pendiente."))
        rows.append(observation("punto_blanco", nil, false, "AXSettings / RSD", "Lector adicional en diagnóstico ampliado."))
        let effective = style ?? UITraitCollection.current.userInterfaceStyle
        let dark: Bool? = effective == .dark ? true : effective == .light ? false : nil
        rows.append(observation("oscuro", dark, style != nil, "UITraitCollection", style != nil ? "Apariencia efectiva de la app sin override." : "Apariencia del proceso; no se asume igual al ajuste global."))
        var raw: UInt64 = 0
        let status = ccRinger(&raw)
        let silent: Bool? = status == 0 && raw <= 1 ? raw == 0 : nil
        rows.append(observation("silencio", silent, false, "Darwin ringerstate", "status=\(status); bruto=\(raw). Referencia histórica 0=silencio; pendiente confirmación en este equipo."))
        rows.append(observation("no_molestar", nil, false, "Atajos", "Se necesita el modo específico, no solo concentración genérica."))
        return StateReport(started: started, observations: rows, origin: origin)
    }
}

@MainActor enum GlobalStateStore {
    static let marker = "clearcontrol.state.snapshot."
    static let title = "ClearControl actualización"
    static let reportKey = "clearcontrol.state.report.v2"
    private static let appliedKey = "clearcontrol.state.applied.v2"
    private static let stamp = "clearcontrol.native.stamp."
    private static var running = false

    static func recordAction(_ id: String, value: Bool) {
        let d = UserDefaults.standard
        d.set(value, forKey: "clearcontrol.native." + id)
        d.set(Date().timeIntervalSince1970, forKey: stamp + id)
    }
    private static func apply(_ report: StateReport) {
        let d = UserDefaults.standard
        guard report.started >= d.double(forKey: appliedKey) else { return }
        for row in report.observations where row.verified {
            guard let value = row.value,
                  ControlSpec.find(row.id)?.isToggle == true, row.id != "grabacion", row.id != "ahorro",
                  report.started >= d.double(forKey: stamp + row.id) else { continue }
            d.set(value, forKey: "clearcontrol.native." + row.id)
            d.set(report.started, forKey: stamp + row.id)
        }
        d.set(report.started, forKey: appliedKey)
        if let data = try? JSONEncoder().encode(report) { d.set(data, forKey: reportKey) }
    }
    static var latest: StateReport? {
        guard let data = UserDefaults.standard.data(forKey: reportKey) else { return nil }
        return try? JSONDecoder().decode(StateReport.self, from: data)
    }
    private static func events(_ list: [UNNotification]) -> [UNNotification] {
        list.filter { $0.request.identifier.hasPrefix(marker) && $0.request.content.title == title }
    }
    // Only the widget provider consumes the snapshot; each successful read applies all
    // verified fields atomically in its own process. Unknowns never become false.
    static func consume() async {
        let center = UNUserNotificationCenter.current()
        let list = events(await center.deliveredNotifications())
        let decoded: [(UNNotification, StateReport)] = list.compactMap { item in
            guard let bytes = item.request.content.userInfo["snapshot"] as? Data,
                  bytes.count < 24_000, let report = try? JSONDecoder().decode(StateReport.self, from: bytes),
                  Date().timeIntervalSince1970 - report.started < 60, report.started <= Date().timeIntervalSince1970 + 1 else { return nil }
            return (item, report)
        }
        if let latest = decoded.max(by: { $0.1.started < $1.1.started }) { apply(latest.1) }
        if !list.isEmpty { center.removeDeliveredNotifications(withIdentifiers: list.map { $0.request.identifier }) }
    }
    static func run(style: UIUserInterfaceStyle? = nil, diagnostic: Bool = false) async throws -> StateReport {
        guard !running else { throw GlobalRefreshError.busy }
        running = true
        defer { running = false }
        let report = await LocalStateReaders.collect(style: style, allowBluetoothPrompt: diagnostic, origin: diagnostic ? "app" : "control")
        apply(report)
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
            ControlCenter.shared.reloadAllControls()
            throw BridgeError.permission
        }
        let old = events(await center.deliveredNotifications()).map { $0.request.identifier }
        let id = marker + UUID().uuidString.lowercased()
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = "Consulta de estados · \(report.observations.filter(\.verified).count) lecturas utilizables"
        content.userInfo = ["snapshot": try JSONEncoder().encode(report)]
        content.sound = nil
        content.interruptionLevel = .passive
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        if !old.isEmpty { center.removeDeliveredNotifications(withIdentifiers: old) }
        for _ in 0..<5 {
            if (await center.deliveredNotifications()).contains(where: { $0.request.identifier == id }) { break }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        ControlCenter.shared.reloadAllControls()
        return report
    }
    static func clearMarkers() async {
        let center = UNUserNotificationCenter.current()
        let ids = events(await center.deliveredNotifications()).map { $0.request.identifier }
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }
}
enum GlobalRefreshError: LocalizedError {
    case busy
    var errorDescription: String? { "Ya hay una consulta de estados en curso." }
}
struct RefreshSystemStatesIntent: AppIntent {
    static let title: LocalizedStringResource = "Actualizar estados de ClearControl"
    static let description = IntentDescription("Consulta los ajustes disponibles sin cambiarlos. Mantiene los estados que no puede verificar.")
    static var openAppWhenRun: Bool = false
    @MainActor func perform() async throws -> some IntentResult {
        _ = try await GlobalStateStore.run()
        return .result()
    }
}
