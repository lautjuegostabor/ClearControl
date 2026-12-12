import Foundation
import Security

// A narrow shared access group; never use an unrestricted team-wide group.
// The actual signed entitlements must grant access to BOTH targets. Merely
// finding a wildcard in the provisioning profile does not establish access.
enum ShortcutBridgeError: LocalizedError {
    case missingProfile, denied(OSStatus), unverified, invalid
    var errorDescription: String? {
        switch self {
        case .missingProfile: return "No se encontró la identidad de la firma instalada."
        case .denied(let s): return "No hay acceso al puente local de Grimoire (Keychain \(s))."
        case .unverified: return "El widget aún no confirmó el puente local. Ejecutá Diagnóstico Grimoire con un widget añadido."
        case .invalid: return "Datos del puente local inválidos."
        }
    }
}

enum ShortcutBridge {
    private static let service = "com.grimoire.widgets.shortcut.bridge.v1"
    private struct Probe: Codable { let id: UUID; let created: Date }
    private struct Ack: Codable {
        let id: UUID
        let seen: Date
        let weatherSource: String?
        let weatherReceived: Date?
        let activityReceived: [String: Date]?
        let interaction: String?
    }
    private struct WeatherPacket: Codable { let json: String; let date: Date }
    private static func group() throws -> String {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let bytes = try? Data(contentsOf: url), bytes.count < 1_000_000,
              let a = bytes.range(of: Data("<plist".utf8)),
              let b = bytes.range(of: Data("</plist>".utf8), in: a.lowerBound..<bytes.endIndex),
              let p = try? PropertyListSerialization.propertyList(from: bytes.subdata(in: a.lowerBound..<b.upperBound), format: nil) as? [String: Any],
              let e = p["Entitlements"] as? [String: Any],
              let app = e["application-identifier"] as? String,
              let prefix = app.split(separator: ".").first,
              !prefix.isEmpty, prefix.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) })
        else { throw ShortcutBridgeError.missingProfile }
        return "\(prefix).com.grimoire.widgets.bridge"
    }
    private static func query(_ account: String) throws -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrAccessGroup as String: try group(),
         kSecAttrService as String: service, kSecAttrAccount as String: account,
         kSecAttrSynchronizable as String: false]
    }
    private static func get<T: Decodable>(_ type: T.Type, _ key: String) throws -> T? {
        var q = try query(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var output: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &output)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw ShortcutBridgeError.denied(status) }
        guard let bytes = output as? Data, bytes.count <= 100_000 else { throw ShortcutBridgeError.invalid }
        return try JSONDecoder().decode(type, from: bytes)
    }
    private static func put<T: Encodable>(_ item: T, _ key: String) throws {
        let bytes = try JSONEncoder().encode(item)
        guard bytes.count <= 100_000 else { throw ShortcutBridgeError.invalid }
        let q = try query(key)
        let status = SecItemUpdate(q as CFDictionary, [kSecValueData as String: bytes] as CFDictionary)
        if status == errSecItemNotFound {
            var add = q
            add[kSecValueData as String] = bytes
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let inserted = SecItemAdd(add as CFDictionary, nil)
            if inserted == errSecDuplicateItem {
                let retried = SecItemUpdate(q as CFDictionary, [kSecValueData as String: bytes] as CFDictionary)
                guard retried == errSecSuccess else { throw ShortcutBridgeError.denied(retried) }
            } else if inserted != errSecSuccess { throw ShortcutBridgeError.denied(inserted) }
        } else if status != errSecSuccess { throw ShortcutBridgeError.denied(status) }
    }
    // Appearance is a separate, cosmetic-only record, scoped to the effective
    // installation. The existing shared group must actually be authorized.
    private static func appearanceKey(_ suffix: String) throws -> String {
        guard let host = AppearanceWire.hostBundleID(bundleURL: Bundle.main.bundleURL,
                   bundleID: Bundle.main.bundleIdentifier ?? "") else {
            throw ShortcutBridgeError.invalid
        }
        return "appearance.v2." + host + "." + suffix
    }
    static func appearanceRequest() throws -> AppearanceRecord? {
        try get(AppearanceRecord.self, appearanceKey("request"))
    }
    static func sendAppearance(_ record: AppearanceRecord) throws {
        try put(record, appearanceKey("request"))
        guard try appearanceRequest() == record else { throw ShortcutBridgeError.invalid }
    }
    static func appearanceTimeline() throws -> AppearanceRecord? {
        try get(AppearanceRecord.self, appearanceKey("timeline"))
    }
    static func acknowledgeAppearance(_ record: AppearanceRecord) throws {
        try put(record, appearanceKey("timeline"))
        guard try appearanceTimeline() == record else { throw ShortcutBridgeError.invalid }
    }
    static func appearanceDescriptor() throws -> AppearanceDescriptorReceipt? {
        try get(AppearanceDescriptorReceipt.self, appearanceKey("descriptor"))
    }
    static func reportAppearance(_ receipt: AppearanceDescriptorReceipt) throws {
        try put(receipt, appearanceKey("descriptor"))
        guard try appearanceDescriptor() == receipt else { throw ShortcutBridgeError.invalid }
    }
    // Read-only on the host; writes originate only in the widget extension.
    static func publishReceipt(_ receipt: ShortcutReceipt.Summary, kind: ShortcutReceipt.Kind) throws {
        guard Bundle.main.bundleURL.lastPathComponent == "GrimoireWidgetsExtension.appex" else {
            throw ShortcutBridgeError.invalid
        }
        try put(receipt, appearanceKey("receipt." + kind.rawValue))
    }
    static func receiptReport(at now: Date = Date()) -> String {
        do {
            return try [ShortcutReceipt.Kind.weather, .activity].map { kind in
                guard let receipt = try get(ShortcutReceipt.Summary.self, appearanceKey("receipt." + kind.rawValue)) else {
                    return kind.label + ": sin comprobante accesible"
                }
                guard (0...86400).contains(now.timeIntervalSince(receipt.received)) else {
                    return kind.label + ": comprobante anterior a 24 h o fecha no válida"
                }
                let date = receipt.received.formatted(date: .abbreviated, time: .shortened)
                let confirmed = receipt.acknowledged.map { $0 >= receipt.received && $0 <= now } ?? false
                return kind.label + ": " + date + (confirmed ? " · timeline confirmado" : " · recibido, timeline pendiente")
            }.joined(separator: "\n")
        } catch {
            return "No hay acceso comprobado al grupo Keychain de widgets. Ejecutá Diagnóstico Grimoire en Atajos para leer los comprobantes directamente en WidgetKit. No equivale a un fallo de clima o actividad."
        }
    }
    static func beginProbe() throws {
        try put(Probe(id: UUID(), created: Date()), "probe")
    }
    static func diagnostic() throws -> String {
        guard let p = try get(Probe.self, "probe") else {
            try beginProbe()
            return "La app puede escribir en el grupo compartido. Esperando respuesta del widget."
        }
        guard let a = try get(Ack.self, "ack"), p.id == a.id, a.seen >= p.created else {
            return "La app puede acceder al grupo compartido; el widget todavía no confirmó la lectura."
        }
        let stamp = a.seen.formatted(.dateTime.day().month().hour().minute().second())
        let weather = a.weatherSource ?? "sin datos"
        let apple = a.weatherReceived.map { $0.formatted(.dateTime.hour().minute().second()) } ?? "no recibido"
        let sources = (a.activityReceived ?? [:]).keys.sorted().joined(separator: ", ")
        return "Puente confirmado por el widget (\(stamp)). Clima activo: \(weather). Apple recibido: \(apple). Actividad recibida: \(sources.isEmpty ? "ninguna" : sources). \(a.interaction ?? "Sin medición de navegación.")"
    }
    static func storeWeather(_ json: String) throws {
        let now = Date()
        _ = try AppleWeatherInput.parse(json, at: now)
        try put(WeatherPacket(json: json, date: now), "weather")
    }
    static func storeActivity(source: String, steps: Int, kcal: Double) throws {
        let now = Date()
        let item = ActivityReading(source: source, steps: steps, activeKcal: kcal, fetchedAt: now)
        guard ActivityDisk.valid(item, at: now) else { throw ActivityError.invalid }
        // Single writer (host), serialized by the AppIntent actor. Bound retention.
        var items = try get([String: ActivityReading].self, "activity") ?? [:]
        items = items.filter { ActivityDisk.valid($0.value, at: now) }
        let key = ActivityDisk.normalize(source)
        guard items.count < 30 || items[key] != nil else { throw ActivityError.invalid }
        items[key] = item
        try put(items, "activity")
    }
    // Called exclusively by the extension's timeline, not by the host. Local
    // caches preserve the existing weather selection and action/navigation logic.
    static func consumeInWidget(at now: Date) {
        if let w = try? get(WeatherPacket.self, "weather"),
           (0..<ForecastDisk.appleFreshness).contains(now.timeIntervalSince(w.date)),
           let cache = try? AppleWeatherInput.parse(w.json, at: w.date), let position = cache.location,
           (ForecastDisk.apple?.fetchedAt ?? .distantPast) < w.date,
           ForecastDisk.location.map({ $0.observedAt <= w.date || $0.near(position) }) ?? true {
            do { try ForecastDisk.updateLocation(position); try ForecastDisk.save(cache, key: ForecastDisk.appleKey) } catch { }
        }
        var received: [String:Date] = [:]
        if let items = try? get([String: ActivityReading].self, "activity") {
            for item in items.values where ActivityDisk.valid(item, at: now) {
                if (ActivityDisk.read(source: item.source, at: now)?.fetchedAt ?? .distantPast) < item.fetchedAt {
                    try? ActivityDisk.save(source: item.source, steps: item.steps, kcal: item.activeKcal, at: item.fetchedAt)
                }
                if let stored = ActivityDisk.read(source: item.source, at: now), stored.fetchedAt >= item.fetchedAt {
                    received[item.source] = stored.fetchedAt
                }
            }
        }
        if let p = try? get(Probe.self, "probe"), p.created <= now {
            try? put(Ack(id:p.id, seen:Date(), weatherSource:ForecastDisk.cached(at:now)?.source,
                         weatherReceived:ForecastDisk.apple?.fetchedAt, activityReceived:received,
                         interaction:WidgetInteraction.diagnostic()), "ack")
        }
    }
}
