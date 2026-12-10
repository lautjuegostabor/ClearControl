import Foundation
import UIKit
import WidgetKit
import AppIntents
import CoreBluetooth
import CoreTelephony
import AVFoundation
import NetworkExtension
import Intents
import Darwin

struct LabRow: Codable, Identifiable, Sendable {
    let key: String
    let name: String
    let result: String
    let ms: Int
    var id: String { key }
    var status: String { String(result.split(separator:":",maxSplits:1).first ?? "unknown") }
    var value: String { String(result.split(separator:":",maxSplits:1).dropFirst().first ?? "") }
}

struct LabEvent: Codable, Sendable {
    let count: Int
    let date: Date
    let pid: Int32
    let phase: String
}

struct LabSnapshot: Codable, Sendable {
    let lane: String
    let count: Int
    let date: Date
    let pid: Int32
    let bundle: String
    let os: String
    let elapsed: Int
    let rows: [LabRow]
    var compact: String { "#\(count) " + date.formatted(.dateTime.hour().minute().second()) }
    var summary: String { "\(rows.filter{$0.status == "ok" || $0.status == "raw"}.count)/\(rows.count) respuestas" }
    static func preview(_ lane: String) -> LabSnapshot {
        .init(lane: lane, count: 0, date: Date(), pid: 0, bundle: "", os: "", elapsed: 0, rows: [])
    }
}

struct LabEnvelope: Codable, Identifiable, Sendable {
    let snapshot: LabSnapshot
    let events: [LabEvent]
    var id: String { snapshot.lane }
    var exportURL: URL? {
        guard let data = try? JSONEncoder().encode(self), data.count <= 14000 else { return nil }
        let payload = data.base64EncodedString().replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"=",with:"")
        return URL(string:"grimoirelab://report?payload="+payload)
    }
    static func decode(_ url: URL) -> LabEnvelope? {
        guard url.scheme == "grimoirelab", url.host == "report",
              let payload = URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems?.first(where:{$0.name=="payload"})?.value,
              payload.count <= 20000 else { return nil }
        var base = payload.replacingOccurrences(of:"-",with:"+").replacingOccurrences(of:"_",with:"/")
        base += String(repeating:"=",count:(4-base.count%4)%4)
        guard let data = Data(base64Encoded:base), data.count <= 14000,
              let result = try? JSONDecoder().decode(LabEnvelope.self,from:data),
              LabStore.lanes.contains(result.snapshot.lane),
              result.snapshot.bundle.hasPrefix("com.clearcontrol.lab"),
              result.snapshot.rows.count <= 70, result.events.count <= 12 else { return nil }
        return result
    }
}

enum LabStore {
    static let lanes = ["static","configured","nocache","connect","system","intent"]
    static func title(_ lane: String) -> String {
        switch lane {
        case "static": return "Proveedor estático"
        case "configured": return "Proveedor configurable"
        case "nocache": return "Sin caché"
        case "connect": return "Conectividad"
        case "system": return "Sistema y pantalla"
        case "intent": return "App Intent"
        case "app": return "Aplicación"
        default: return lane
        }
    }
    @MainActor static func events(_ lane: String) -> [LabEvent] {
        guard let data=UserDefaults.standard.data(forKey:"lab.events."+lane),
              let value=try? JSONDecoder().decode([LabEvent].self,from:data) else { return [] }
        return value
    }
    @MainActor static func addEvent(_ lane: String, _ count: Int, _ phase: String) {
        var values=events(lane)
        values.append(.init(count:count,date:Date(),pid:getpid(),phase:phase))
        if let data=try? JSONEncoder().encode(Array(values.suffix(12))) {
            UserDefaults.standard.set(data,forKey:"lab.events."+lane)
        }
    }
    @MainActor static func begin(_ lane: String) -> Int {
        let key="lab.count."+lane
        let count=UserDefaults.standard.integer(forKey:key)+1
        UserDefaults.standard.set(count,forKey:key)
        addEvent(lane,count,"inicio")
        return count
    }
    @MainActor static func save(_ snapshot: LabSnapshot) {
        let key="lab.snapshot."+snapshot.lane
        addEvent(snapshot.lane,snapshot.count,"fin")
        if let old=read(snapshot.lane), old.count>snapshot.count { return }
        if let data=try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data,forKey:key)
        }
    }
    @MainActor static func read(_ lane: String) -> LabSnapshot? {
        guard let data=UserDefaults.standard.data(forKey:"lab.snapshot."+lane) else { return nil }
        return try? JSONDecoder().decode(LabSnapshot.self,from:data)
    }
    @MainActor static func envelopes() -> [LabEnvelope] {
        lanes.compactMap { lane in read(lane).map { .init(snapshot:$0,events:events(lane)) } }
    }
}

// No persistent background service. A timed-out private read is not reissued until
// the original worker returns, and unknown/timeout is never interpreted as false.
private final class LabOnce: @unchecked Sendable {
    private let lock=NSLock()
    private var continuation: CheckedContinuation<String,Never>?
    init(_ continuation: CheckedContinuation<String,Never>) { self.continuation=continuation }
    func finish(_ value: String) {
        lock.lock()
        let c=continuation
        continuation=nil
        lock.unlock()
        c?.resume(returning:value)
    }
}

private enum LabWorkers {
    static let lock=NSLock()
    static var pending=Set<String>()
    static let queue=DispatchQueue(label:"com.clearcontrol.lab.read",qos:.utility,attributes:.concurrent)
    private static func claim(_ key: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return pending.insert(key).inserted
    }
    private static func release(_ key: String) {
        lock.lock(); pending.remove(key); lock.unlock()
    }
    static func run(_ key: String, name: String) async -> LabRow {
        let start=Date()
        guard claim(key) else {
            return .init(key:key,name:name,result:"unknown:lectura anterior pendiente",ms:0)
        }
        let value=await withCheckedContinuation { (continuation: CheckedContinuation<String,Never>) in
            let once=LabOnce(continuation)
            queue.async {
                let result=autoreleasepool { LabReadPrivate(key) }
                release(key)
                once.finish(String(result.prefix(220)))
            }
            DispatchQueue.global(qos:.utility).asyncAfter(deadline:.now()+1.8) {
                once.finish("timeout:1800 ms")
            }
        }
        return .init(key:key,name:name,result:value,ms:Int(Date().timeIntervalSince(start)*1000))
    }
    static func vpn() async -> LabRow {
        let start=Date()
        guard claim("vpn.public") else {
            return .init(key:"vpn.public",name:"VPN propia (NEVPNManager)",result:"unknown:consulta previa pendiente",ms:0)
        }
        let result=await withCheckedContinuation { (c:CheckedContinuation<String,Never>) in
            let once=LabOnce(c)
            let manager=NEVPNManager.shared()
            manager.loadFromPreferences { error in
                defer { release("vpn.public") }
                if let e=error as NSError? { once.finish("error:\(e.domain)/\(e.code)") }
                else { once.finish("raw:enabled=\(manager.isEnabled) status=\(manager.connection.status.rawValue) (solo configuración propia)") }
            }
            DispatchQueue.global(qos:.utility).asyncAfter(deadline:.now()+1.8) { once.finish("timeout:1800 ms") }
        }
        return .init(key:"vpn.public",name:"VPN propia (NEVPNManager)",result:result,ms:Int(Date().timeIntervalSince(start)*1000))
    }
}

private final class LabBluetoothDelegate: NSObject, CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {}
}

@MainActor enum LabRunner {
    static let connectReaders: [(String,String)] = [
        ("airplane","Avión · RadiosPreferences"),
        ("wifi.power","Wi-Fi · WFClient.powered"),
        ("wifi.flags","Wi-Fi · wifiUIStateFlags (bruto)"),
        ("wifi.mobile","Wi-Fi · MobileWiFi / permiso"),
        ("bt.power","BluetoothManager.powered"),
        ("bt.enabled","BluetoothManager.enabled"),
        ("bt.state","BluetoothManager.bluetoothState"),
        ("cellular","Datos · CTDataSettings"),
        ("cellular.c","Datos · interfaz C (disponibilidad)"),
        ("hotspot","Compartir internet · CTTetheringStatus"),
        ("airdrop","AirDrop · SharingUI"),
        ("notice.cell","Datos · aviso candidato"),
        ("notice.bt","Bluetooth · aviso candidato"),
        ("notice.tether","Hotspot · aviso candidato"),
        ("notice.vpn","VPN · aviso candidato"),
        ("ent.airdrop","Firma · ajustes AirDrop"),
        ("ent.wifi","Firma · acceso Wi-Fi"),
        ("ent.vpn","Firma · VPN"),
        ("ent.ne","Firma · NetworkExtension")
    ]
    static let systemReaders: [(String,String)] = [
        ("night","Night Shift · CoreBrightness"),
        ("white","Punto blanco · AXSettings"),
        ("focus","No molestar · DNDState"),
        ("ringer","Silencio · estado publicado (bruto)"),
        ("rotation","Bloqueo rotación · SpringBoard"),
        ("white.helper","Punto blanco · AXTripleClick"),
        ("dark.meta","Oscuro · lector UIKitServices (ABI)"),
        ("torch.meta","Linterna · AVFlashlight (ABI)"),
        ("notice.dark","Oscuro · aviso candidato"),
        ("notice.power","Ahorro · aviso candidato"),
        ("notice.ringer","Silencio · aviso candidato"),
        ("notice.night","Night Shift · aviso candidato"),
        ("ent.group","Firma · App Groups")
    ]
    static func item(_ key:String,_ name:String,_ value:String) -> LabRow {
        .init(key:key,name:name,result:value,ms:0)
    }
    static func bluetooth(prompt:Bool) async -> LabRow {
        let start=Date()
        let auth=CBCentralManager.authorization
        guard auth == .allowedAlways || (prompt && auth == .notDetermined) else {
            return item("bt.public","Bluetooth · CoreBluetooth","unknown:autorización=\(auth.rawValue)")
        }
        let delegate=LabBluetoothDelegate()
        let manager=CBCentralManager(delegate:delegate,queue:.main,options:[CBCentralManagerOptionShowPowerAlertKey:false])
        for _ in 0..<12 {
            if manager.state != .unknown && manager.state != .resetting { break }
            try? await Task.sleep(nanoseconds:100_000_000)
        }
        let state=manager.state
        let authorization=CBCentralManager.authorization
        withExtendedLifetime(delegate) {}
        let result = state == .poweredOn || state == .poweredOff ?
            "raw:adapter=\(state.rawValue) auth=\(authorization.rawValue)" : "unknown:adapter=\(state.rawValue) auth=\(authorization.rawValue)"
        return .init(key:"bt.public",name:"Bluetooth · CoreBluetooth",result:result,ms:Int(Date().timeIntervalSince(start)*1000))
    }
    static func publicSystem(style: UIUserInterfaceStyle?) async -> [LabRow] {
        var rows=[item("power","Ahorro · ProcessInfo","ok:\(ProcessInfo.processInfo.isLowPowerModeEnabled ? 1:0)")]
        let device=UIDevice.current
        let was=device.isBatteryMonitoringEnabled
        device.isBatteryMonitoringEnabled=true
        for _ in 0..<4 {
            if device.batteryState != .unknown { break }
            try? await Task.sleep(nanoseconds:75_000_000)
        }
        let battery=device.batteryState
        device.isBatteryMonitoringEnabled=was
        rows.append(item("charger","Cargador · UIDevice",battery == .unknown ? "unknown:UIDevice" : "raw:\(battery.rawValue)"))
        let effective=style ?? UITraitCollection.current.userInterfaceStyle
        rows.append(item("appearance","Apariencia · UIKit","raw:\(effective.rawValue) (proceso; no interruptor global)"))
        rows.append(item("appearance.screen","Apariencia · pantalla","raw:\(UIScreen.main.traitCollection.userInterfaceStyle.rawValue)"))
        rows.append(item("orientation.device","Rotación · orientación observada","raw:\(device.orientation.rawValue); no equivale al bloqueo"))
        rows.append(item("screen.brightness","Pantalla · brillo","raw:\(UIScreen.main.brightness)"))
        if let camera=AVCaptureDevice.default(for:.video), camera.hasTorch {
            rows.append(item("torch","Linterna · AVFoundation","raw:active=\(camera.isTorchActive) mode=\(camera.torchMode.rawValue) available=\(camera.isTorchAvailable) level=\(camera.torchLevel)"))
        } else {
            rows.append(item("torch","Linterna · AVFoundation","unknown:sin dispositivo con linterna"))
        }
        rows.append(item("capture","Captura · UIScreen","raw:\(UIScreen.main.isCaptured) (grabación o duplicación; no distingue)"))
        let focus=INFocusStatusCenter.default
        if focus.authorizationStatus == .authorized, let focused=focus.focusStatus.isFocused {
            rows.append(item("focus.public","Concentración · Intents","raw:\(focused) (no identifica No molestar)"))
        } else {
            rows.append(item("focus.public","Concentración · Intents","unknown:autorización=\(focus.authorizationStatus.rawValue)"))
        }
        return rows
    }
    static func privateRows(_ candidates:[(String,String)]) async -> [LabRow] {
        await withTaskGroup(of:LabRow.self) { group in
            for (key,name) in candidates {
                group.addTask { await LabWorkers.run(key,name:name) }
            }
            var result:[LabRow]=[]
            for await row in group { result.append(row) }
            let order=Dictionary(uniqueKeysWithValues:candidates.enumerated().map{($0.element.0,$0.offset)})
            return result.sorted{ (order[$0.key] ?? 999) < (order[$1.key] ?? 999) }
        }
    }
    static func snapshot(_ lane:String, promptBluetooth:Bool=false, style:UIUserInterfaceStyle?=nil, extra:String?=nil) async -> LabSnapshot {
        let date=Date()
        let count=LabStore.begin(lane)
        var rows=[LabRow]()
        switch lane {
        case "connect":
            async let privateResult=privateRows(connectReaders)
            async let vpn=LabWorkers.vpn()
            async let wifiPath=LabPassive.path(true)
            async let cellPath=LabPassive.path(false)
            let bt=await bluetooth(prompt:promptBluetooth)
            let data=CTCellularData().restrictedState
            rows=[bt,item("cellular.public","Datos · permiso de esta app","raw:\(data.rawValue) (no interruptor global)")]
            rows += await privateResult
            rows.append(await vpn)
            rows += LabPassive.interfaces()
            rows.append(LabPassive.scopes())
            rows.append(await wifiPath)
            rows.append(await cellPath)
        case "system":
            async let privateResult=privateRows(systemReaders)
            rows=await publicSystem(style:style)
            rows += await privateResult
        case "app":
            async let connection=snapshot("connect",promptBluetooth:promptBluetooth,style:style)
            async let system=snapshot("system",style:style)
            let (a,b)=await (connection,system)
            rows=a.rows+b.rows
        default:
            rows=[item("lowpower.reference","Ahorro · referencia independiente","ok:\(ProcessInfo.processInfo.isLowPowerModeEnabled ? 1:0)"),
                  item("render.trait","Apariencia · contexto","raw:\(UITraitCollection.current.userInterfaceStyle.rawValue)")]
            if let extra=extra { rows.append(item("configuration","Configuración","raw:"+String(extra.prefix(60)))) }
        }
        let result=LabSnapshot(lane:lane,count:count,date:date,pid:getpid(),bundle:Bundle.main.bundleIdentifier ?? "unknown",os:ProcessInfo.processInfo.operatingSystemVersionString,elapsed:Int(Date().timeIntervalSince(date)*1000),rows:rows)
        LabStore.save(result)
        return result
    }
}

struct LabDiagnosticIntent: AppIntent {
    static let title: LocalizedStringResource = "Registrar pulsación de laboratorio"
    static let isDiscoverable=false
    static var openAppWhenRun: Bool=false
    @Parameter(title:"Canal") var lane:String
    init() {}
    init(_ lane:String) { self.lane=lane }
    func perform() async throws -> some IntentResult {
        _=await LabRunner.snapshot("intent",extra:lane)
        return .result()
    }
}

struct LabReportRefreshIntent: AppIntent {
    static let title: LocalizedStringResource = "Actualizar informe del laboratorio"
    static let isDiscoverable=false
    static var openAppWhenRun: Bool=false
    func perform() async throws -> some IntentResult {
        WidgetCenter.shared.reloadTimelines(ofKind:"com.clearcontrol.lab.report")
        return .result()
    }
}
