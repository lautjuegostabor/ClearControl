import Foundation
import Network
import CFNetwork
import Darwin
import UIKit

// Passive observations only. No packets, scans, network changes, identifiers,
// special entitlements, or arbitrary private-domain preference access.
enum LabPassive {
    static func interfaces() -> [LabRow] {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let head=first else {
            return [.init(key:"net.flags",name:"Interfaces · flags",result:"error:getifaddrs",ms:0)]
        }
        defer { freeifaddrs(head) }
        var flags:[String:UInt32]=[:], addresses:[String:Int]=[:]
        var cursor:UnsafeMutablePointer<ifaddrs>?=head
        while let current=cursor {
            let row=current.pointee
            let name=String(cString:row.ifa_name)
            let accepted=["en0","awdl0","llw0","ap1","bridge100"].contains(name) || name.hasPrefix("pdp_ip") || name.hasPrefix("utun") || name.hasPrefix("ipsec") || name.hasPrefix("ppp")
            if accepted, let addr=row.ifa_addr {
                if addr.pointee.sa_family == UInt8(AF_LINK) { flags[name]=row.ifa_flags }
                if addr.pointee.sa_family == UInt8(AF_INET) || addr.pointee.sa_family == UInt8(AF_INET6) { addresses[name,default:0]+=1 }
            }
            cursor=row.ifa_next
        }
        func describe(_ name:String)->String {
            guard let f=flags[name] else {return name+":abs"}
            return "\(name):U\(f & UInt32(IFF_UP) != 0 ? 1:0)R\(f & UInt32(IFF_RUNNING) != 0 ? 1:0)A\(addresses[name,default:0])"
        }
        func row(_ key:String,_ name:String,_ names:[String])->LabRow {
            .init(key:key,name:name,result:"raw:"+names.map(describe).joined(separator:" "),ms:0)
        }
        let cellular=flags.keys.filter{$0.hasPrefix("pdp_ip")}.sorted()
        let tunnels=flags.keys.filter{$0.hasPrefix("utun") || $0.hasPrefix("ipsec") || $0.hasPrefix("ppp")}.sorted()
        return [
            row("net.wifi","Wi-Fi/AirDrop · interfaces",["en0","awdl0","llw0"]),
            row("net.cell","Datos · interfaces",Array(cellular.prefix(6))),
            row("net.hotspot","Hotspot · interfaces",["ap1","bridge100"]),
            row("net.tunnel","VPN · interfaces",Array(tunnels.prefix(8)))
        ]
    }
    static func scopes() -> LabRow {
        guard let settings=CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String:Any],
              let scoped=settings["__SCOPED__"] as? [String:Any] else {
            return .init(key:"vpn.scopes",name:"VPN · ámbitos CFNetwork",result:"unknown:sin ámbitos visibles",ms:0)
        }
        let names=scoped.keys.filter{$0.hasPrefix("utun") || $0.hasPrefix("ppp") || $0.hasPrefix("ipsec") || $0.hasPrefix("tun") || $0.hasPrefix("tap")}.sorted()
        return .init(key:"vpn.scopes",name:"VPN · ámbitos CFNetwork",result:"raw:count=\(names.count) \(names.prefix(8).joined(separator:",")); no identifica VPN",ms:0)
    }
    static func path(_ wifi:Bool) async -> LabRow {
        let start=Date()
        let value=await withCheckedContinuation { (c:CheckedContinuation<String,Never>) in
            LabPathSample(wifi,c).start()
        }
        return .init(key:wifi ? "net.path.wifi":"net.path.cell",name:wifi ? "Wi-Fi · política NWPath":"Datos · política NWPath",result:value,ms:Int(Date().timeIntervalSince(start)*1000))
    }
}

private final class LabPathSample: @unchecked Sendable {
    private let queue=DispatchQueue(label:"lab.path.sample")
    private let monitor:NWPathMonitor
    private let kind:NWInterface.InterfaceType
    private var continuation:CheckedContinuation<String,Never>?
    init(_ wifi:Bool,_ c:CheckedContinuation<String,Never>) {
        kind=wifi ? .wifi:.cellular
        monitor=NWPathMonitor(requiredInterfaceType:wifi ? .wifi:.cellular)
        continuation=c
    }
    func start() {
        queue.async {
            self.monitor.pathUpdateHandler={ [weak self] path in
                guard let self=self else{return}
                let reason=path.status == .unsatisfied ? String(describing:path.unsatisfiedReason):"-"
                let types=path.availableInterfaces.map{String(describing:$0.type)}.joined(separator:",")
                self.finish("raw:\(path.status) reason=\(reason) uses=\(path.usesInterfaceType(self.kind)) types=\(types)")
            }
            self.queue.asyncAfter(deadline:.now()+0.8){self.finish("timeout:800 ms")}
            self.monitor.start(queue:self.queue)
        }
    }
    private func finish(_ text:String) {
        guard let c=continuation else{return}
        continuation=nil
        monitor.pathUpdateHandler=nil
        monitor.cancel()
        c.resume(returning:text)
    }
}
