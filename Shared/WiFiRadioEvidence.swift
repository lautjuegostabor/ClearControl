import Foundation
import Network
import Darwin

// Network policy and link evidence, not Internet reachability. No connections,
// packet probes, SSID access, scans, private Wi-Fi services or new entitlements.
struct WiFiRadioEvidence: Sendable {
    let value: Bool?
    let detail: String

    enum PathKind: Sendable {
        case usableWiFi, explicitWiFiDenial, ambiguous
    }

    static func classify(_ kind: PathKind) -> Bool? {
        switch kind {
        case .usableWiFi: return true
        case .explicitWiFiDenial: return false
        case .ambiguous: return nil
        }
    }

    fileprivate static func from(_ path: NWPath) -> Self {
        let kind: PathKind
        if path.status == .unsatisfied && path.unsatisfiedReason == .wifiDenied {
            // Network.framework path.h: the user has disabled Wi-Fi.
            // Policy can mask other reasons; this is not a universal power API.
            kind = .explicitWiFiDenial
        } else if path.status == .satisfied && path.usesInterfaceType(.wifi) {
            kind = .usableWiFi
        } else {
            // No route, VPN inactive, restricted access, and association
            // pending do NOT establish that the radio is disabled.
            kind = .ambiguous
        }
        let reason = path.status == .unsatisfied ? String(describing: path.unsatisfiedReason) : "-"
        let types = path.availableInterfaces.map { String(describing: $0.type) }.joined(separator: ",")
        return .init(value: classify(kind), detail: "status=\(path.status); reason=\(reason); usesWiFi=\(path.usesInterfaceType(.wifi)); interfaces=\(types)")
    }

    static func read() async -> Self {
        await withCheckedContinuation { continuation in
            let request = WiFiPathRead(continuation)
            request.start()
        }
    }

    // Separate observation for diagnostics only. Unlike the old IP-address
    // count, AF_LINK exists independently of an assigned IP address.
    // Interface flags alone are not promoted to a radio-state verdict.
    static func linkFlags() -> String {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let head = first else { return "interfaces no disponibles" }
        defer { freeifaddrs(head) }
        var cursor: UnsafeMutablePointer<ifaddrs>? = head
        var rows: [String] = []
        while let item = cursor {
            let entry = item.pointee
            if let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK) {
                let name = String(cString: entry.ifa_name)
                if ["en0", "awdl0", "llw0"].contains(name) {
                    let flags = entry.ifa_flags
                    rows.append("\(name): up=\((flags & UInt32(IFF_UP)) != 0), running=\((flags & UInt32(IFF_RUNNING)) != 0)")
                }
            }
            cursor = entry.ifa_next
        }
        return rows.isEmpty ? "sin interfaces candidatas AF_LINK" : rows.sorted().joined(separator: "; ")
    }
}

// One bounded passive observation. All completion and timeout handling is
// serialized on the same queue, so the continuation can only be resumed once.
private final class WiFiPathRead: @unchecked Sendable {
    private let queue = DispatchQueue(label: "grimoire.wifi.policy")
    private let monitor = NWPathMonitor(requiredInterfaceType: .wifi)
    private var continuation: CheckedContinuation<WiFiRadioEvidence, Never>?

    init(_ continuation: CheckedContinuation<WiFiRadioEvidence, Never>) {
        self.continuation = continuation
    }

    func start() {
        queue.async {
            self.monitor.pathUpdateHandler = { [weak self] path in
                self?.finish(WiFiRadioEvidence.from(path))
            }
            self.queue.asyncAfter(deadline: .now() + .milliseconds(300)) {
                self.finish(.init(value: nil, detail: "sin respuesta inicial en 300 ms"))
            }
            self.monitor.start(queue: self.queue)
        }
    }

    private func finish(_ result: WiFiRadioEvidence) {
        guard let completion = continuation else { return }
        continuation = nil
        monitor.pathUpdateHandler = nil
        monitor.cancel()
        completion.resume(returning: result)
    }
}
