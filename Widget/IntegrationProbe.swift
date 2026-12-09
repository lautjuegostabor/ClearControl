import Foundation
import os

@_silgen_name("cc_integration_wifi") private func integrationWiFi() -> Int32

// One outstanding synchronous read per service. Timeouts return unknown, never false.
// A timed-out worker may still be blocked; do not queue additional calls behind it.
private final class IntegrationGate: @unchecked Sendable {
    static let shared = IntegrationGate()
    private let lock = NSLock()
    private var active = Set<String>()
    func enter(_ id: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return active.insert(id).inserted
    }
    func leave(_ id: String) {
        lock.lock(); defer { lock.unlock() }
        active.remove(id)
    }
}

private final class IntegrationCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Int32?, Never>?
    init(_ continuation: CheckedContinuation<Int32?, Never>) {
        self.continuation = continuation
    }
    func finish(_ value: Int32?) {
        lock.lock()
        let c = continuation
        continuation = nil
        lock.unlock()
        c?.resume(returning: value)
    }
}

enum IntegrationProbe {
    struct Result {
        let value: Bool?
        let label: String
    }
    private static let log = Logger(subsystem: "com.clearcontrol.app", category: "IntegrationProbe")
    private static func bounded(_ id: String, read: @escaping @Sendable () -> Int32) async -> Int32? {
        guard IntegrationGate.shared.enter(id) else { return nil }
        return await withCheckedContinuation { continuation in
            let completion = IntegrationCompletion(continuation)
            DispatchQueue.global(qos: .utility).async {
                defer { IntegrationGate.shared.leave(id) }
                completion.finish(read())
            }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + .milliseconds(450)) {
                completion.finish(nil)
            }
        }
    }
    static func read(_ id: String) async -> Result? {
        let raw: Int32?
        switch id {
        case "ahorro":
            raw = ProcessInfo.processInfo.isLowPowerModeEnabled ? 1 : 0
        case "avion":
            raw = await bounded(id) { LocalStateReaders.airplaneRaw() }
        case "wifi":
            // Candidate: radio power, not temporary Control Center disconnection.
            raw = await bounded(id) { integrationWiFi() }
        default:
            return nil
        }
        let value: Bool? = raw == 1 ? true : raw == 0 ? false : nil
        let state = value.map { $0 ? "Activado" : "Desactivado" } ?? "Sin lectura"
        let stamp = Date().formatted(date: .omitted, time: .standard)
        let source = id == "wifi" ? "Radio (prueba)" : "Sistema"
        log.info("provider id=\(id, privacy: .public) source=\(source, privacy: .public) state=\(state, privacy: .public) at=\(stamp, privacy: .public)")
        return .init(value: value, label: source + ": " + state + " · " + stamp)
    }
}
