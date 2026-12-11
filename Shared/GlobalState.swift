import Foundation
import UIKit
import WidgetKit
import AppIntents
import UserNotifications
import CoreBluetooth
import CoreTelephony
import CFNetwork
import Intents
import Darwin

@_silgen_name("cc_local_airplane") private func ccAirplane() -> Int32
@_silgen_name("cc_local_whitepoint") private func ccWhitePoint() -> Int32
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
    var isExternalCompletion: Bool { origin == "consulta local + Atajos" }
    func isNewer(than other: StateReport) -> Bool {
        started > other.started || (started == other.started && isExternalCompletion && !other.isExternalCompletion)
    }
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
private final class RadioObserver: NSObject, CBCentralManagerDelegate {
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
    // Passive, scoped VPN evidence. An older published Actions implementation
    // uses CFNetwork proxy scope names rather than counting all kernel tunnels.
    // Scope presence does not identify the user's chosen VPN, and absence
    // is inconclusive (e.g. some WireGuard configurations). Never expose proxy
    // addresses, credentials, hostnames or values in the diagnostic report.
    static func vpnScopeEvidence() -> String {
        guard let raw = CFNetworkCopySystemProxySettings()?.takeRetainedValue(),
              let settings = raw as? [String: Any],
              let scopes = settings["__SCOPED__"] as? [String: Any] else {
            return "ámbitos de red no disponibles"
        }
        let prefixes = ["tap", "tun", "ppp", "ipsec", "utun"]
        let matches = scopes.keys.filter { name in
            prefixes.contains(where: { name.hasPrefix($0) })
        }.sorted()
        // Include counts, not arbitrary interface labels, in shared reports.
        return "ámbitos de túnel=" + String(matches.count) + "; no identifica una VPN particular ni excluye falsos negativos"
    }

    // The screen trait has precedent in a non-jailbroken third-party intent
    // extension. It is a candidate for system appearance; the effective
    // presentation can still differ by host or override.
    static func screenAppearanceEvidence() -> Bool? {
        switch UIScreen.main.traitCollection.userInterfaceStyle {
        case .light: return false
        case .dark: return true
        default: return nil
        }
    }

    // Return only an explicit, supported boolean. A failed private call is nil.
    static func airplaneState() -> Bool? {
        let value = ccAirplane()
        switch value {
        case 0: return false
        case 1: return true
        default: return nil
        }
    }
    // The actual AXSettings setting, unlike a screen-brightness heuristic.
    // Lab returned a boolean in the app; correctness in the extension
    // still needs the on/off contrast before it can be called validated.
    static func whitePointState() -> Bool? {
        switch ccWhitePoint() {
        case 0: return false
        case 1: return true
        default: return nil
        }
    }
    static func calibratedSilentState() -> Bool? {
        guard let zeroIsSilent = RefreshPreferences.saved.zeroIsSilent,
              let raw = ringerRaw() else { return nil }
        return raw == 0 ? zeroIsSilent : !zeroIsSilent
    }
    // CoreBluetooth reports the adapter, not the stock Control Center's
    // temporary-disconnect presentation. Grimoire's action toggles the adapter.
    // No permission prompt, scanning, connection or restoration in providers.
    static func bluetoothAdapterState(allowPrompt: Bool = false, waitSteps: Int = 6) async -> (value: Bool?, detail: String) {
        let authorization = CBCentralManager.authorization
        guard authorization == .allowedAlways || (allowPrompt && authorization == .notDetermined) else {
            return (nil, "Permiso Bluetooth no concedido")
        }
        let observer = RadioObserver()
        let manager = CBCentralManager(delegate: observer, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
        defer { withExtendedLifetime(observer) {} }
        for _ in 0..<waitSteps {
            if manager.state != .unknown && manager.state != .resetting { break }
            if Task.isCancelled { return (nil, "Consulta cancelada") }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        let state = manager.state
        let value: Bool? = state == .poweredOn ? true : state == .poweredOff ? false : nil
        return (value, "Adaptador CoreBluetooth: " + String(state.rawValue))
    }
    static func ringerRaw() -> UInt64? {
        var raw: UInt64 = 0
        return ccRinger(&raw) == 0 && raw <= 1 ? raw : nil
    }
    // One authoritative selection policy for both the provider and explicit
    // refreshes. A candidate, unavailable result or ambiguous result must
    // never replace a previously known value.
    static func liveState(_ id: String) async -> Bool? {
        switch id {
        case "avion": return airplaneState()
        case "bluetooth": return (await bluetoothAdapterState()).value
        case "ahorro": return ProcessInfo.processInfo.isLowPowerModeEnabled
        case "silencio": return calibratedSilentState()
        // The following are deliberately not promoted from diagnostic
        // evidence until their exact semantics are established in a provider.
        case "wifi", "datos", "airdrop", "hotspot", "vpn", "linterna",
             "rotacion", "nocturna", "punto_blanco", "oscuro", "no_molestar",
             "grabacion":
            return nil
        default: return nil
        }
    }

    static func collect(style: UIUserInterfaceStyle? = nil, allowBluetoothPrompt: Bool = false, origin: String, zeroIsSilent: Bool?) async -> StateReport {
        let started = Date().timeIntervalSince1970
        var rows: [StateObservation] = []
        let airplane = ccAirplane()
        rows.append(observation("avion", airplane >= 0 ? airplane == 1 : nil, true, "RadiosPreferences", airplane >= 0 ? "Validado en iOS 27.2.1 (app); acceso desde extensión pendiente." : "Sin acceso"))
        rows.append(observation("airdrop", nil, false, "Sharing", "No hay un lector acreditado de los tres modos."))
        let counts = networkCounts()
        // Both paths are passive and bounded. Run together, not serially.
        async let wifiRead = NetworkRadioEvidence.read(.wifi)
        async let cellularRead = NetworkRadioEvidence.read(.cellular)
        let links = NetworkRadioEvidence.linkFlags()
        let (wifi, cellular) = await (wifiRead, cellularRead)
        rows.append(observation("wifi", wifi.value, false, "Network / política Wi-Fi", wifi.detail + " · " + links + " · contraste encendido sin asociación y desconexión temporal pendiente"))
        let permission = CTCellularData().restrictedState
        rows.append(observation("datos", cellular.value, false, "Network / política celular", cellular.detail + " · permiso local=" + String(describing: permission) + " · la restricción de esta app no acredita el interruptor general"))
        let bluetooth = await bluetoothAdapterState(allowPrompt: allowBluetoothPrompt, waitSteps: 30)
        rows.append(observation("bluetooth", bluetooth.value, bluetooth.value != nil, "CoreBluetooth", bluetooth.detail + "; no equivale a desconexión temporal."))
        rows.append(observation("hotspot", nil, false, "getifaddrs", counts.map { "bridge100=\($0.hotspot); no equivale a permitir conexiones." } ?? "sin interfaces"))
        let tunnelCount = counts.map { "utun con direcciones=" + String($0.vpn) } ?? "sin interfaces"
        rows.append(observation("vpn", nil, false, "CFNetwork / ámbitos de red", vpnScopeEvidence() + " · " + tunnelCount + "; LocalDevVPN y túneles del sistema pueden contaminar ambas señales."))
        rows.append(observation("linterna", nil, false, "AVFoundation", "Lector anterior descartado en dispositivo real."))
        rows.append(observation("rotacion", nil, false, "CoreDevice", "getDisplayInfo descartado; no girar el dispositivo."))
        rows.append(observation("ahorro", ProcessInfo.processInfo.isLowPowerModeEnabled, true, "ProcessInfo", "Bajo consumo."))
        let charging = await BatteryEventState.nativeCharging()
        rows.append(observation("Cargador", charging, false, "UIDevice", "Lectura directa; validación de ambos estados desde extensión pendiente."))
        rows.append(observation("nocturna", nil, false, "CoreBrightness", "Consulta segura del estado binario pendiente."))
        rows.append(observation("punto_blanco", whitePointState(), false, "AXSettings", "Lector directo candidato; contraste encendido/apagado y acceso desde extensión pendientes."))
        let effective = style ?? UITraitCollection.current.userInterfaceStyle
        let dark: Bool? = effective == .dark ? true : effective == .light ? false : nil
        let screen = screenAppearanceEvidence()
        let screenDetail = screen.map { $0 ? "oscuro" : "claro" } ?? "desconocido"
        rows.append(observation("oscuro", style != nil ? dark : screen, style != nil && dark != nil, "UIKit / rasgos de pantalla", "pantalla=" + screenDetail + " · " + (style != nil ? "Apariencia efectiva de la app sin override." : "Candidato desde extensión; no se asume igual al ajuste global.")))
        var raw: UInt64 = 0
        let status = ccRinger(&raw)
        let silent: Bool? = status == 0 && raw <= 1 ? (raw == 0 ? (zeroIsSilent ?? true) : !(zeroIsSilent ?? true)) : nil
        rows.append(observation("silencio", silent, zeroIsSilent != nil, "Darwin ringerstate", "status=\(status); bruto=\(raw). " + (zeroIsSilent == nil ? "Sin calibrar: 0=silencio según referencia histórica." : "Correspondencia calibrada por el usuario.")))
        // Read the already-authorized public signal only. Never ask for
        // permission in a provider and never equate generic Focus with DND.
        rows.append(observation("grabacion", nil, false, "Grabación del sistema", "Usá el control nativo de grabación de iOS."))
        let focus = INFocusStatusCenter.default
        let focusDetail = focus.authorizationStatus == .authorized
            ? (focus.focusStatus.isFocused.map { String($0) } ?? "desconocido")
            : "no autorizado"
        rows.append(observation("no_molestar", nil, false, "Intents / estado compartido de Focus", "Focus genérico=" + focusDetail + " · no identifica el modo No molestar"))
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

    // A request and a read have separate provenance, even when their values agree.
    private static let observedStamp = "clearcontrol.native.observedAt."
    static func lastReadDate(_ id: String) -> Date? {
        let defaults = UserDefaults.standard
        let time = defaults.double(forKey: observedStamp + id)
        guard time > 0, time == defaults.double(forKey: stamp + id) else { return nil }
        return Date(timeIntervalSince1970: time)
    }

    // Preserve the requested state while the legacy Shortcuts action settles.
    // A recent request is not an observation, and is not shown in the UI as such.
    static func hasRecentAction(_ id: String) -> Bool {
        let d = UserDefaults.standard
        let time = d.double(forKey: stamp + id)
        return time > 0 && d.double(forKey: observedStamp + id) != time &&
            Date().timeIntervalSince1970 - time < 2.5
    }

    static func recordAction(_ id: String, value: Bool) {
        let d = UserDefaults.standard
        d.removeObject(forKey: observedStamp + id)
        d.set(value, forKey: "clearcontrol.native." + id)
        d.set(Date().timeIntervalSince1970, forKey: stamp + id)
    }
    // Persist only an actual non-nil read. A provider that started before a
    // more recent action or snapshot cannot replace that newer fallback.
    @discardableResult
    static func recordObservation(_ id: String, value: Bool, started: Double) -> Bool {
        guard id != "ahorro", id != "grabacion",
              ControlSpec.find(id)?.isToggle == true, started.isFinite else { return false }
        let d = UserDefaults.standard
        guard started >= d.double(forKey: stamp + id) else { return false }
        d.set(value, forKey: "clearcontrol.native." + id)
        d.set(started, forKey: stamp + id)
        d.set(started, forKey: observedStamp + id)
        return true
    }
    private static func apply(_ report: StateReport) {
        let d = UserDefaults.standard
        guard report.started >= d.double(forKey: appliedKey) else { return }
        if let prior = latest, prior.isNewer(than: report) { return }
        for row in report.observations where row.verified && row.id != "wifi" && !(row.id == "datos" && row.source.contains("Network")) {
            guard let value = row.value else { continue }
            recordObservation(row.id, value: value, started: report.started)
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
    static func consume(_ delivered: [UNNotification]) {
        let center = UNUserNotificationCenter.current()
        RefreshPreferences.consume(delivered, remove: true)
        let list = events(delivered)
        let decoded: [(UNNotification, StateReport)] = list.compactMap { item in
            guard let bytes = item.request.content.userInfo["snapshot"] as? Data,
                  bytes.count < 24_000, let report = try? JSONDecoder().decode(StateReport.self, from: bytes),
                  Date().timeIntervalSince1970 - report.started < 60, report.started <= Date().timeIntervalSince1970 + 1 else { return nil }
            return (item, report)
        }
        if let latest = decoded.max(by: { $1.1.isNewer(than: $0.1) }) { apply(latest.1) }
        if !list.isEmpty { center.removeDeliveredNotifications(withIdentifiers: list.map { $0.request.identifier }) }
    }
    static func run(style: UIUserInterfaceStyle? = nil, diagnostic: Bool = false) async throws -> StateReport {
        guard !running else { throw GlobalRefreshError.busy }
        running = true
        defer { running = false }
        let center = UNUserNotificationCenter.current()
        RefreshPreferences.consume(await center.deliveredNotifications(), remove: Bundle.main.bundlePath.hasSuffix(".appex"))
        let prefs = RefreshPreferences.saved
        let report = await LocalStateReaders.collect(style: style, allowBluetoothPrompt: diagnostic, origin: diagnostic ? "app" : "control", zeroIsSilent: prefs.zeroIsSilent)
        try await publish(report)
        if prefs.externalQueries { try await ExternalStateQueries.request(report) }
        return latest?.started == report.started ? (latest ?? report) : report
    }

    static func publish(_ report: StateReport) async throws {
        apply(report)
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
            ControlCenter.shared.reloadAllControls()
            throw BridgeError.permission
        }
        let existing = events(await center.deliveredNotifications())
        // A slow Shortcuts callback must not erase a newer refresh event.
        for event in existing {
            if let data = event.request.content.userInfo["snapshot"] as? Data,
               let other = try? JSONDecoder().decode(StateReport.self, from: data),
               other.isNewer(than: report) { return }
        }
        let old = existing.map { $0.request.identifier }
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
    }
    static func clearMarkers() async {
        let center = UNUserNotificationCenter.current()
        let all = await center.deliveredNotifications()
        let ids = events(all).map { $0.request.identifier } + all.filter {
            $0.request.identifier.hasPrefix(ExternalStateQueries.prefix) && $0.request.content.title == "ClearControl" || FocusChangeBridge.isObservation($0.request)
        }.map { $0.request.identifier }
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
