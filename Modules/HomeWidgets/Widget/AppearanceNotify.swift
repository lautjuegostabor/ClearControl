import Foundation
import Darwin
import GWNotify

// Public Darwin Notify 64-bit state. ONLY a cosmetic selection travels here.
// Namespace is device-global and not an authenticated or confidential IPC channel.
// Never use this mechanism for signing, identifiers beyond the scope, health, etc.
enum AppearanceWire {
    static func encode(_ record: AppearanceRecord, tag: UInt64) -> UInt64? {
        guard record.valid, tag <= 7, record.revision > 0 else { return nil }
        return (record.revision << 5) | (UInt64(record.mode) << 3) | tag
    }
    static func decode(_ raw: UInt64, tag: UInt64) -> AppearanceRecord? {
        guard raw != 0, raw & 7 == tag else { return nil }
        let record = AppearanceRecord(mode: Int((raw >> 3) & 3),
            changedAt: Date(timeIntervalSinceReferenceDate: Double(raw >> 5) / 1000))
        return record.valid && record.revision == raw >> 5 ? record : nil
    }
    // BariStore makes extension IDs children of the effective host ID, and can
    // reuse an arbitrary App ID. Read the actual container's signed Info.plist,
    // not a guessed suffix or the original project bundle identifier.
    static func hostBundleID(bundleURL: URL, bundleID: String) -> String? {
        if bundleURL.pathExtension != "appex" { return bundleID }
        let plugins = bundleURL.deletingLastPathComponent()
        let host = plugins.deletingLastPathComponent()
        guard plugins.lastPathComponent == "PlugIns", host.pathExtension == "app",
              let bytes = try? Data(contentsOf: host.appendingPathComponent("Info.plist")), bytes.count <= 1_000_000,
              let plist = try? PropertyListSerialization.propertyList(from: bytes, options: [], format: nil) as? [String: Any],
              let identifier = plist["CFBundleIdentifier"] as? String,
              !identifier.isEmpty, bundleID.hasPrefix(identifier + ".") else { return nil }
        return identifier
    }
    static func namespace(hostBundleID: String) -> String? {
        guard !hostBundleID.isEmpty, hostBundleID.utf8.count <= 155,
              hostBundleID.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 46 || $0 == 45 }) else { return nil }
        return hostBundleID + ".grimoire.widgets.appearance.notify.v2"
    }
}
enum AppearanceNotifyError: LocalizedError {
    case invalidNamespace, invalidValue, operation(String, UInt32), readback
    var errorDescription: String? {
        switch self {
        case .invalidNamespace: return "Identidad de Grimoire no reconocida."
        case .invalidValue: return "Valor de apariencia inválido."
        case .operation(let name, let status): return "Darwin Notify \(name): \(status)."
        case .readback: return "El sistema no conservó el valor enviado."
        }
    }
}
final class AppearanceNotifyChannel {
    private let token: Int32
    init(_ name: String) throws {
        var t: Int32 = -1
        let status = name.withCString { GWNotifyRegister($0, &t) }
        guard status == 0 else { throw AppearanceNotifyError.operation("registro",status) }
        token = t
    }
    deinit { _ = GWNotifyCancel(token) }
    func read() throws -> UInt64 {
        var value: UInt64 = 0
        let status = GWNotifyGetState(token,&value)
        guard status == 0 else { throw AppearanceNotifyError.operation("lectura",status) }
        return value
    }
    func write(_ value: UInt64) throws {
        let status = GWNotifySetState(token,value)
        guard status == 0 else { throw AppearanceNotifyError.operation("escritura",status) }
        guard try read() == value else { throw AppearanceNotifyError.readback }
    }
}
final class AppearanceNotifyBus {
    let request: AppearanceNotifyChannel
    let timeline: AppearanceNotifyChannel
    let descriptor: AppearanceNotifyChannel
    init(namespace: String) throws {
        request = try AppearanceNotifyChannel(namespace + ".request")
        timeline = try AppearanceNotifyChannel(namespace + ".timeline")
        descriptor = try AppearanceNotifyChannel(namespace + ".descriptor")
    }
    // Retain registration tokens for the lifetime of each cooperating process.
    // The state is transient; the actual preference is saved locally in each process.
    private static let lock = NSLock()
    private static var cached: AppearanceNotifyBus?
    static func shared() throws -> AppearanceNotifyBus {
        lock.lock(); defer { lock.unlock() }
        if let cached { return cached }
        guard let host = AppearanceWire.hostBundleID(bundleURL: Bundle.main.bundleURL, bundleID: Bundle.main.bundleIdentifier ?? ""),
              let name = AppearanceWire.namespace(hostBundleID: host) else { throw AppearanceNotifyError.invalidNamespace }
        let result = try AppearanceNotifyBus(namespace: name)
        cached = result
        return result
    }
    func readRequest() throws -> AppearanceRecord? {
        AppearanceWire.decode(try request.read(),tag:7)
    }
    func send(_ record: AppearanceRecord) throws {
        guard let raw = AppearanceWire.encode(record,tag:7) else { throw AppearanceNotifyError.invalidValue }
        try request.write(raw)
    }
    func readTimeline() throws -> AppearanceRecord? {
        AppearanceWire.decode(try timeline.read(),tag:4)
    }
    func acknowledge(_ record: AppearanceRecord) throws {
        guard let raw = AppearanceWire.encode(record,tag:4) else { throw AppearanceNotifyError.invalidValue }
        if try timeline.read() != raw { try timeline.write(raw) }
    }
    func readDescriptor() throws -> AppearanceDescriptorReceipt? {
        let raw = try descriptor.read()
        guard let outcome = AppearanceDescriptorOutcome(rawValue:Int(raw & 7)),
              let record = AppearanceWire.decode(raw,tag:UInt64(outcome.rawValue)) else { return nil }
        return AppearanceDescriptorReceipt(record:record,outcome:outcome)
    }
    func report(_ receipt: AppearanceDescriptorReceipt) throws {
        guard let raw = AppearanceWire.encode(receipt.record,tag:UInt64(receipt.outcome.rawValue)) else {
            throw AppearanceNotifyError.invalidValue
        }
        if try descriptor.read() != raw { try descriptor.write(raw) }
    }
}


// Independent fixed-material receipts. Cosmetic observations only; no app
// identifiers beyond the existing effective namespace, no user content.
// These are extension-side readbacks, not proof of SpringBoard composition.
enum FixedMaterialReceipt {
    static let names = ["Hello Glass", "Álbum Glass", "Álbum Glass Oval", "Info Glass"]
    private static let values = ["sin lectura", "estilo 0", "estilo 1", "estilo 2", "otro estilo", "duplicados distintos", "getter no disponible"]
    private static let lock = NSLock()
    private static var channels: [Int: AppearanceNotifyChannel] = [:]
    private static func channel(_ index: Int) throws -> AppearanceNotifyChannel {
        lock.lock(); defer { lock.unlock() }
        if let existing = channels[index] { return existing }
        guard names.indices.contains(index),
              let host = AppearanceWire.hostBundleID(bundleURL: Bundle.main.bundleURL, bundleID: Bundle.main.bundleIdentifier ?? ""),
              let scope = AppearanceWire.namespace(hostBundleID: host) else { throw AppearanceNotifyError.invalidNamespace }
        let created = try AppearanceNotifyChannel(scope + ".fixedMaterial." + String(index))
        channels[index] = created
        return created
    }
    static func publish(index: Int, before: Int, after: Int, source: Int) {
        guard values.indices.contains(before), values.indices.contains(after), (1...2).contains(source) else { return }
        let seconds = UInt64(Date().timeIntervalSince1970)
        let raw = (seconds << 8) | (UInt64(source) << 6) | (UInt64(after) << 3) | UInt64(before)
        do { try channel(index).write(raw) }
        catch { /* Optional diagnostic transport; no appearance change. */ }
    }
    static func report() -> String {
        names.enumerated().map { index, name in
            do {
                let raw = try channel(index).read()
                guard raw != 0 else { return name + ": sin comprobante" }
                let before = Int(raw & 7), after = Int((raw >> 3) & 7), source = Int((raw >> 6) & 3)
                let seconds = Double(raw >> 8)
                guard values.indices.contains(before), values.indices.contains(after), (1...2).contains(source),
                      seconds > 0, seconds <= Date().timeIntervalSince1970 + 60 else { return name + ": comprobante inválido" }
                let date = Date(timeIntervalSince1970: seconds)
                return name + ": " + values[before] + " → " + values[after] + " · " + (source == 1 ? "todos" : "actuales") + " · " + date.formatted(date: .abbreviated, time: .standard)
            } catch { return name + ": transporte no disponible" }
        }.joined(separator: "\n")
    }
}
