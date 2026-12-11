import Foundation
import Network
import Darwin

// Network policy and link evidence, not Internet reachability. No connections,
// packet probes, SSID access, scans, private Wi-Fi services or new entitlements.
struct NetworkRadioEvidence: Sendable {
    enum Radio: String, Sendable { case wifi, cellular }
    let value: Bool?
    let detail: String

    // A usable path proves the interface can carry traffic. An unsatisfied
    // path, including a per-app policy denial, cannot prove global radio off.
    var confirmedEnabled: Bool? { value == true ? true : nil }

    enum PathKind: Sendable {
        case usableInterface, explicitRadioDenial, ambiguous
    }

    static func classify(_ kind: PathKind) -> Bool? {
        switch kind {
        case .usableInterface: return true
        case .explicitRadioDenial: return false
        case .ambiguous: return nil
        }
    }

    fileprivate static func from(_ path: NWPath, radio: Radio) -> Self {
        let required: NWInterface.InterfaceType = radio == .wifi ? .wifi : .cellular
        let reasonMatches = path.status == .unsatisfied &&
            (radio == .wifi ? path.unsatisfiedReason == .wifiDenied : path.unsatisfiedReason == .cellularDenied)
        let kind: PathKind
        if reasonMatches {
            // Network.framework path.h describes explicit user radio denial.
            // Policy can mask other reasons; this is not a universal power API.
            kind = .explicitRadioDenial
        } else if path.status == .satisfied && path.usesInterfaceType(required) {
            kind = .usableInterface
        } else {
            // No route, VPN inactive, restricted access, and association
            // pending do NOT establish that the radio is disabled.
            kind = .ambiguous
        }
        let reason = path.status == .unsatisfied ? String(describing: path.unsatisfiedReason) : "-"
        let types = path.availableInterfaces.map { String(describing: $0.type) }.joined(separator: ",")
        return .init(value: classify(kind), detail: "status=\(path.status); reason=\(reason); radio=\(radio.rawValue); usesRequired=\(path.usesInterfaceType(required)); interfaces=\(types)")
    }

    static func read(_ radio: Radio) async -> Self {
        await withCheckedContinuation { continuation in
            let request = RadioPathRead(radio, continuation)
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
                if ["en0", "awdl0", "llw0", "bridge100"].contains(name) || name.hasPrefix("pdp_ip") || name.hasPrefix("utun") {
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
private final class RadioPathRead: @unchecked Sendable {
    private let queue: DispatchQueue
    private let monitor: NWPathMonitor
    private let radio: NetworkRadioEvidence.Radio
    private var continuation: CheckedContinuation<NetworkRadioEvidence, Never>?

    init(_ radio: NetworkRadioEvidence.Radio, _ continuation: CheckedContinuation<NetworkRadioEvidence, Never>) {
        self.radio = radio
        self.queue = DispatchQueue(label: "grimoire.radio.policy." + radio.rawValue)
        self.monitor = NWPathMonitor(requiredInterfaceType: radio == .wifi ? .wifi : .cellular)
        self.continuation = continuation
    }

    func start() {
        queue.async {
            self.monitor.pathUpdateHandler = { [weak self] path in
                guard let self else { return }
                self.finish(NetworkRadioEvidence.from(path, radio: self.radio))
            }
            self.queue.asyncAfter(deadline: .now() + .milliseconds(300)) {
                self.finish(.init(value: nil, detail: "sin respuesta inicial en 300 ms"))
            }
            self.monitor.start(queue: self.queue)
        }
    }

    private func finish(_ result: NetworkRadioEvidence) {
        guard let completion = continuation else { return }
        continuation = nil
        monitor.pathUpdateHandler = nil
        monitor.cancel()
        completion.resume(returning: result)
    }
}
