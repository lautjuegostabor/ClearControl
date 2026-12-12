import UIKit
import Foundation
import SwiftUI
import Security
import BackgroundTasks
import UserNotifications
import UniformTypeIdentifiers
import CryptoKit
import LocalAuthentication

@_silgen_name("grimoire_signing_cancel_refresh")
private func nativeCancelRefresh()
@_silgen_name("grimoire_signing_refresh")
private func nativeRefresh(_ directory: UnsafePointer<CChar>,_ data: UnsafePointer<UInt8>,_ count: Int) -> UnsafeMutablePointer<CChar>?
@_silgen_name("grimoire_signing_free")
private func nativeFree(_ pointer: UnsafeMutablePointer<CChar>)

private struct EmbeddedProfile {
    let bundleID: String
    let uuid: String
    let team: String
    let signingCertificateSHA256: String?
    let expires: Date
    let bytes: Data
    init?(_ bundle: Bundle) {
        guard let id=bundle.bundleIdentifier,
              let url=bundle.url(forResource:"embedded",withExtension:"mobileprovision"),
              let data=try? Data(contentsOf:url),data.count <= 1_000_000,
              let start=data.range(of:Data("<plist".utf8)),let end=data.range(of:Data("</plist>".utf8),in:start.lowerBound..<data.endIndex),
              let p=try? PropertyListSerialization.propertyList(from:data.subdata(in:start.lowerBound..<end.upperBound),format:nil) as? [String:Any],
              let uuid=p["UUID"] as? String,let team=(p["TeamIdentifier"] as? [String])?.first,let exp=p["ExpirationDate"] as? Date else {return nil}
        bundleID=id;self.uuid=uuid;self.team=team;bytes=data
        let fingerprint=(bundle.object(forInfoDictionaryKey:"GrimoireSigningCertificateSHA256") ?? bundle.object(forInfoDictionaryKey:"ClearSignCertificateSHA256")) as? String
        let certs=p["DeveloperCertificates"] as? [Data] ?? []
        let matches=certs.filter{cert in SHA256.hash(data:cert).map{String(format:"%02x",$0)}.joined()==fingerprint}
        if let fingerprint,matches.count==1,
           let notAfter=(bundle.object(forInfoDictionaryKey:"GrimoireSigningCertificateExpires") ?? bundle.object(forInfoDictionaryKey:"ClearSignCertificateExpires")) as? NSNumber,
           notAfter.doubleValue.isFinite,notAfter.doubleValue>0 {
            signingCertificateSHA256=fingerprint
            expires=min(exp,Date(timeIntervalSince1970:notAfter.doubleValue))
        }else{
            signingCertificateSHA256=nil;expires=exp
        }
    }
    // Inventory is explicit: never silently renew a subset of the installed app.
    // Read effective bundle identifiers from the signed bundles (sideload may rewrite them).
    static let requiredExtensions = ["GrimoireControlsExtension.appex", "GrimoireWidgetsExtension.appex"]
    static let requiredCount = 1 + requiredExtensions.count
    static func installed() -> [EmbeddedProfile] {
        guard let main=EmbeddedProfile(.main),let dir=Bundle.main.builtInPlugInsURL,
              let urls=try? FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil) else{return []}
        let extensions=urls.filter{$0.pathExtension=="appex"}
        guard extensions.count==requiredExtensions.count,
              Set(extensions.map(\.lastPathComponent))==Set(requiredExtensions) else{return []}
        var profiles=[main]
        for name in requiredExtensions {
            guard let url=extensions.first(where:{$0.lastPathComponent==name}),
                  let ext=Bundle(url:url).flatMap(EmbeddedProfile.init),
                  ext.team==main.team,ext.bundleID.hasPrefix(main.bundleID+".") else{return []}
            profiles.append(ext)
        }
        guard Set(profiles.map(\.bundleID)).count==requiredCount,
              Set(profiles.map(\.uuid)).count==requiredCount else{return []}
        return profiles
    }
}

private struct GrimoireSigningError: LocalizedError {
    let message:String
    var errorDescription:String? {message}
}
// Sensitive exported BariStore session and pairing material never leaves device.
// Only Keychain retains it between runs. No Apple password or signing private key.
private enum GrimoireSigningVault {
    static let service="com.grimoire.signing"
    static let account="baristore-session-v1"
    static var query:[String:Any] {[kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:account]}
    static func load()->[String:Data]? {
        var q=query;q[kSecReturnData as String]=true;q[kSecMatchLimit as String]=kSecMatchLimitOne
        var out:CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary,&out)==errSecSuccess,let d=out as? Data else{return nil}
        return try? JSONDecoder().decode([String:Data].self,from:d)
    }
    static func save(_ entries:[String:Data]) throws {
        let d=try JSONEncoder().encode(entries)
        var q=query;q[kSecValueData as String]=d;q[kSecAttrAccessible as String]=kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status=SecItemUpdate(query as CFDictionary,[kSecValueData as String:d,kSecAttrAccessible as String:kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly] as CFDictionary)
        if status==errSecItemNotFound {
            guard SecItemAdd(q as CFDictionary,nil)==errSecSuccess else{throw GrimoireSigningError(message:"No se pudo guardar la sesión en Keychain.")}
        } else if status != errSecSuccess {throw GrimoireSigningError(message:"No se pudo actualizar Keychain.")}
    }
    static func erase(){SecItemDelete(query as CFDictionary)}
    static func allowed(_ name:String)->Bool {
        if ["account.plist","pairing.plist","anisette-server","host-uuid","device-port"].contains(name){return true}
        return name.hasPrefix("anisette-") && name.hasSuffix(".plist") && !name.contains("/") && !name.contains("..") && name.count<200
    }
    static func readFolder(_ url:URL) throws -> [String:Data] {
        let scoped=url.startAccessingSecurityScopedResource()
        defer {if scoped{url.stopAccessingSecurityScopedResource()}}
        let files=try FileManager.default.contentsOfDirectory(at:url,includingPropertiesForKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        var result:[String:Data]=[:];var size=0
        for item in files where allowed(item.lastPathComponent) {
            let v=try item.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard v.isRegularFile==true,v.isSymbolicLink != true,let n=v.fileSize,n<=256_000 else{continue}
            size += n
            guard size<=1_000_000 else{throw GrimoireSigningError(message:"Exportación demasiado grande.")}
            result[item.lastPathComponent]=try Data(contentsOf:item)
        }
        return try validateSession(result)
    }
    static func validateSession(_ result:[String:Data]) throws -> [String:Data] {
        guard result.count<=64,result.allSatisfy({allowed($0.key) && $0.value.count<=256_000}),result.values.reduce(0,{$0+$1.count})<=1_000_000 else{throw GrimoireSigningError(message:"Respaldo de sesión inválido.")}
        guard result["account.plist"] != nil,result["pairing.plist"] != nil,
              let route=result["anisette-server"].flatMap({String(data:$0,encoding:.utf8)}),
              route.hasPrefix("https://"),result.keys.contains(where:{$0.hasPrefix("anisette-") && $0.hasSuffix(".plist")})
        else{throw GrimoireSigningError(message:"Faltan sesión, identidad de anisette o emparejamiento.")}
        return result
    }
}
private struct SignRequest:Encodable {
    struct Item:Encodable {let bundleID:String;let profile:String;let signingCertificateSHA256:String?}
    let bundles:[Item]
    let previousExpiry:UInt64
}
private struct SignResult:Decodable {
    let ok:Bool
    let expiry:UInt64?
    let code:String?
    let installedID:String?
    let profilesVerified:Bool?
}
private struct SignReceipt:Codable {
    let installation:String
    let expiry:Date
    let at:Date
}

@MainActor final class GrimoireSigning:ObservableObject {
    static let shared=GrimoireSigning()
    static var taskID: String? {
        let ids = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String] ?? []
        let matches = ids.filter { $0.hasSuffix(".signing") }
        return matches.count == 1 ? matches.first : nil
    }
    @Published private(set) var configured=false
    @Published private(set) var status="Sin configurar"
    @Published private(set) var running=false
    @Published private(set) var setupActive=false
    @Published private(set) var expiry:Date?
    @Published var automatic:Bool {
        didSet {UserDefaults.standard.set(automatic,forKey:"grimoire.signing.auto");schedule();Task{await notifications()}}
    }
    private var registered=false
    private let receiptKey="grimoire.signing.receipt.readback.v2"
    private let attemptKey="grimoire.signing.attempt"
    private let alertIDs=["grimoire.signing.warning48","grimoire.signing.warning24"]
    private let alertPreferenceKey="grimoire.signing.expiryAlerts.enabled.v1"
    @Published private(set) var alertStatus="Comprobá los avisos de vencimiento."
    @Published private(set) var alertPermissionDenied=false
    private var alertsEnabled: Bool {
        // Preserve the previous automatic-renewal users' existing reminders.
        UserDefaults.standard.object(forKey: alertPreferenceKey) as? Bool ?? automatic
    }
    private init(){automatic=UserDefaults.standard.bool(forKey:"grimoire.signing.auto");update()}
    private func installation(_ profiles:[EmbeddedProfile])->String {
        let bytes=Data(profiles.map{$0.bundleID+":"+$0.uuid}.joined(separator:"|").utf8)
        return SHA256.hash(data:bytes).map{String(format:"%02x",$0)}.joined()
    }
    private func currentExpiry(_ profiles:[EmbeddedProfile])->Date? {
        guard let embedded=profiles.map(\.expires).min(),profiles.count==EmbeddedProfile.requiredCount else{return nil}
        if let d=UserDefaults.standard.data(forKey:receiptKey),let r=try? JSONDecoder().decode(SignReceipt.self,from:d),
           r.installation==installation(profiles){return max(embedded,r.expiry)}
        return embedded
    }
    func update(){
        configured=GrimoireSigningVault.load() != nil
        expiry=currentExpiry(EmbeddedProfile.installed())
        if !configured{status="Configurá tu cuenta Apple y el emparejamiento directamente en Grimoire."}
        else if expiry==nil{status="No se pudieron leer los tres perfiles incluidos."}
        else if status=="Sin configurar" || status.hasPrefix("Configurá"){status="Sesión guardada. Pendiente de renovación comprobada."}
    }
    func register(){
        guard !registered else{return}
        guard let taskID = Self.taskID else { status = "Falta el identificador efectivo de renovación."; return }
        if let root = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false) {
            try? FileManager.default.removeItem(at: root.appendingPathComponent("GrimoireSigning-Transient", isDirectory: true))
        }
        registered=BGTaskScheduler.shared.register(forTaskWithIdentifier:taskID,using:nil){task in
            guard let task=task as? BGProcessingTask else{task.setTaskCompleted(success:false);return}
            Task{@MainActor in Self.shared.handle(task)}
        }
        if !registered{status="iOS no registró la tarea de renovación automática."}
    }
    func setSetupActive(_ active: Bool) {
        setupActive = active
        schedule()
    }
    func schedule(){
        guard registered, let taskID = Self.taskID else{return}
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier:taskID)
        guard !setupActive,automatic,configured,let expiry,expiry>Date() else{return}
        let earliest=max(Date().addingTimeInterval(60),expiry.addingTimeInterval(-5*86400))
        let last=Date(timeIntervalSince1970:UserDefaults.standard.double(forKey:attemptKey))
        let req=BGProcessingTaskRequest(identifier:taskID)
        req.earliestBeginDate=max(earliest,last.addingTimeInterval(6*3600))
        req.requiresNetworkConnectivity=true
        req.requiresExternalPower=false
        do{try BGTaskScheduler.shared.submit(req)}catch{status="iOS no aceptó programar la renovación. "+error.localizedDescription}
    }
    @discardableResult func importSession(_ url:URL, fromSetup: Bool = false) -> Bool {
        guard !running, !setupActive || fromSetup else{return false}
        do{
            let data=try GrimoireSigningVault.readFolder(url)
            try GrimoireSigningVault.save(data)
            configured=true;status="Sesión importada. Probá renovar ahora."
            update();schedule()
            Task{await notifications()}
            return true
        }catch{status=error.localizedDescription;return false}
    }
    func forget(){
        guard !running,!setupActive else{return}
        UserDefaults.standard.set(false, forKey: alertPreferenceKey)
        automatic=false;GrimoireSigningVault.erase();configured=false
        status="Sesión eliminada de Keychain."
        alertStatus="Avisos desactivados."
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers:alertIDs)
    }
    func enableAlerts() async {
        let center = UNUserNotificationCenter.current()
        alertStatus = "Comprobando permiso de notificaciones…"
        do {
            let settings = await center.notificationSettings()
            if settings.authorizationStatus == .notDetermined || settings.authorizationStatus == .provisional {
                _ = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            }
            let actual = await center.notificationSettings()
            alertPermissionDenied = actual.authorizationStatus == .denied
            guard actual.authorizationStatus == .authorized || actual.authorizationStatus == .provisional else {
                alertStatus = "Avisos no autorizados. Abrí Ajustes y permití las notificaciones de Grimoire."
                return
            }
            UserDefaults.standard.set(true, forKey: alertPreferenceKey)
            await notifications()
        } catch { alertStatus = "No se pudo habilitar avisos: " + error.localizedDescription }
    }
    func inspectAlerts() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        alertPermissionDenied = settings.authorizationStatus == .denied
        if alertPermissionDenied {
            alertStatus = "Notificaciones desactivadas en Ajustes."
            return
        }
        guard alertsEnabled else { alertStatus = "Avisos no habilitados."; return }
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
            alertStatus = "Falta autorizar las notificaciones."; return
        }
        let pending = await center.pendingNotificationRequests().filter { alertIDs.contains($0.identifier) }
        if !pending.isEmpty {
            alertStatus = "Avisos programados: " + String(pending.count) + "."
        } else if let expiry, expiry <= Date().addingTimeInterval(24*3600) {
            alertStatus = "Vencimiento próximo o alcanzado. Revisá la fecha de firma."
        } else {
            alertStatus = "No hay avisos pendientes. Tocá Habilitar avisos para programarlos."
        }
    }
    private func notifications() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: alertIDs)
        guard alertsEnabled else { alertStatus = "Avisos no habilitados."; return }
        let settings = await center.notificationSettings()
        alertPermissionDenied = settings.authorizationStatus == .denied
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
            alertStatus = "Notificaciones no autorizadas."; return
        }
        guard let expiry else { alertStatus = "Permiso concedido, pero no se conoce el vencimiento."; return }
        guard expiry > Date() else { alertStatus = "Firma vencida. Recuperá la instalación con el firmador original."; return }
        var expected = Set<String>()
        var errors: [String] = []
        for (id,days) in zip(alertIDs,[2.0,1.0]) {
            let remaining = expiry.addingTimeInterval(-days*86400).timeIntervalSinceNow
            guard remaining > 0 else { continue }
            let c = UNMutableNotificationContent()
            c.title = "Grimoire: revisá la firma"
            c.body = "No hay confirmación de una renovación posterior. Abrí Grimoire o el firmador original antes del vencimiento."
            c.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1,remaining), repeats: false)
            do {
                try await center.add(UNNotificationRequest(identifier: id, content: c, trigger: trigger))
                expected.insert(id)
            } catch { errors.append(error.localizedDescription) }
        }
        let pending = Set(await center.pendingNotificationRequests().map { $0.identifier })
        let verified = expected.intersection(pending).count
        if !errors.isEmpty || verified != expected.count {
            alertStatus = "Avisos confirmados: " + String(verified) + ". No se pudieron verificar todos. " + errors.joined(separator: "; ")
        } else if verified == 0 {
            alertStatus = "Permiso concedido. Faltan menos de 24 h: revisá ahora el vencimiento."
        } else {
            alertStatus = "Avisos programados y verificados: " + String(verified) + (verified == 2 ? " (48 h y 24 h antes)." : " (24 h antes).")
        }
    }
    private func handle(_ task:BGProcessingTask){
        let work=Task{@MainActor in await renew(automaticRun:true)}
        task.expirationHandler={work.cancel();nativeCancelRefresh()}
        Task{@MainActor in
            let success=await work.value
            task.setTaskCompleted(success:success)
            schedule()
        }
    }
    func cancelCurrentRenewal() { if running { nativeCancelRefresh() } }
    func renew(automaticRun:Bool=false) async -> Bool {
        guard !running,!setupActive,let data=GrimoireSigningVault.load() else{return false}
        let profiles=EmbeddedProfile.installed()
        guard profiles.count==EmbeddedProfile.requiredCount,let until=currentExpiry(profiles) else{status="Faltan perfiles válidos de Grimoire, Controles o Widgets.";return false}
        guard until>Date() else{status="Firma vencida: volvé a firmar la instalación con tu firmador.";return false}
        if automaticRun {
            guard automatic,until.timeIntervalSinceNow<=5*86400 else{return true}
            let last=UserDefaults.standard.double(forKey:attemptKey)
            guard Date().timeIntervalSince1970-last>=6*3600 else{return false}
        }
        running=true;status="Solicitando perfiles de Grimoire, Controles y Widgets…"
        UserDefaults.standard.set(Date().timeIntervalSince1970,forKey:attemptKey)
        // Schedule the next attempt before network I/O, even if iOS terminates this task.
        schedule()
        defer{running=false;schedule();Task{await notifications()}}
        let request=SignRequest(bundles:profiles.map{.init(bundleID:$0.bundleID,profile:$0.bytes.base64EncodedString(),signingCertificateSHA256:$0.signingCertificateSHA256)},
                                previousExpiry:UInt64(max(0,until.timeIntervalSince1970)))
        guard let encoded=try? JSONEncoder().encode(request) else{return false}
        do{
            try Task.checkCancellation()
            let response=try await Task.detached(priority:.utility){
                try Self.runNative(data:data,request:encoded)
            }.value
            try Task.checkCancellation()
            // Preserve the prior session on failure.
            guard response.result.ok,response.result.profilesVerified == true,let e=response.result.expiry else{
                status="Renovación no confirmada: "+Self.explanation(response.result.code)
                return false
            }
            try GrimoireSigningVault.save(response.files)
            let new=Date(timeIntervalSince1970:Double(e))
            guard new>until else{status="El vencimiento no se extendió.";return false}
            let receipt=SignReceipt(installation:installation(profiles),expiry:new,at:Date())
            UserDefaults.standard.set(try JSONEncoder().encode(receipt),forKey:receiptKey)
            expiry=new;status="Los tres perfiles nuevos se comprobaron en el dispositivo. Vigencia de ejecución aún sujeta a iOS."
            return true
        }catch{status="Renovación no confirmada: "+error.localizedDescription;return false}
    }
    nonisolated private static func runNative(data:[String:Data],request:Data) throws -> (result:SignResult,files:[String:Data]){
        let fm=FileManager.default
        let root=try fm.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true)
        var dir=root.appendingPathComponent("GrimoireSigning-Transient",isDirectory:true)
        // Only a single native invocation is permitted by the coordinator.
        try? fm.removeItem(at:dir)
        try fm.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.protectionKey:FileProtectionType.completeUntilFirstUserAuthentication,.posixPermissions:0o700])
        var rv=URLResourceValues();rv.isExcludedFromBackup=true;try dir.setResourceValues(rv)
        defer{try? fm.removeItem(at:dir)}
        for (name,bytes) in data where GrimoireSigningVault.allowed(name){
            let target=dir.appendingPathComponent(name)
            try bytes.write(to:target,options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
            try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:target.path)
        }
        let pointer:UnsafeMutablePointer<CChar>?=dir.path.withCString{path in
            request.withUnsafeBytes{raw in
                guard let p=raw.bindMemory(to:UInt8.self).baseAddress else{return nil}
                return nativeRefresh(path,p,request.count)
            }
        }
        guard let pointer else{throw GrimoireSigningError(message:"El motor no respondió.")}
        defer{nativeFree(pointer)}
        let response=try JSONDecoder().decode(SignResult.self,from:Data(String(cString:pointer).utf8))
        let updated=try GrimoireSigningVault.readFolder(dir)
        return (response,updated)
    }
    private static func explanation(_ code:String?)->String{
        switch code{
        case "renewal_identity_missing","renewal_identity_rejected":return "identidad Anisette no disponible o rechazada; sesión original conservada."
        case "session_unavailable","session_route_invalid":return "sesión de Apple no disponible. Requiere configuración local explícita."
        case "vpn_or_pairing_unavailable","pairing_missing":return "LocalDevVPN o emparejamiento no disponible."
        case "expected_grimoire_profiles":return "faltan los perfiles de Grimoire, Controles o Widgets."
        case "certificate_changed","entitlements_changed","profile_identity_mismatch","device_mismatch":return "el perfil no coincide con la firma instalada; no se instaló."
        case "profile_not_extended":return "Apple todavía no extendió el vencimiento. Se conserva la vigencia anterior; el intento automático se reprogramará."
        case "signing_certificate_expires":return "el certificado de firma limita el vencimiento. Renovar perfiles no puede prolongarlo; requiere firma nueva."
        case "refresh_cancelled":return "iOS interrumpió la tarea; no se confirmó un nuevo vencimiento."
        case "profile_readback_partial":return "renovación parcial: solo una parte de los perfiles nuevos está en el dispositivo."
        case "profile_readback_missing":return "ninguno de los tres perfiles nuevos se encontró en el dispositivo."
        case "profile_readback_unavailable","profile_readback_refused","profile_readback_invalid":return "no se pudo comprobar la lista de perfiles del dispositivo."
        case "device_install_uncertain","device_install_unconfirmed","device_install_failed":return "instalación incierta; no se registró un nuevo vencimiento."
        case "portal:team_not_authorized":return "la cuenta de firma no pertenece al equipo que firmó esta copia. Usá la instalación con otra cuenta."
        case "update_newer_build_required":return "el IPA debe tener un build superior al instalado."
        case "update_installed_app_missing":return "no se encontró la instalación original; no se reemplazó ninguna app."
        case "bootstrap_same_team_use_renew":return "esta cuenta ya pertenece al equipo de la instalación. Usá Renovar ahora."
        case "bootstrap_select_single_team":return "la cuenta no tiene un único equipo seleccionable. No se solicitó certificado."
        case "bootstrap_already_installed":return "ya existe una copia con esta cuenta. Abrila; no se reemplazó."
        case "bootstrap_original_ipa_required","bootstrap_same_version_required":return "seleccioná el IPA original sin firmar de esta misma versión."
        case "portal:certificate:apple_code=7460":return "Apple no permite otro certificado. No se revocó ninguno."
        case "timeout","bootstrap_timeout":return "tiempo de espera agotado; comprobá si aparece la copia nueva antes de repetir."
        default:return code ?? "error sin detalle."
        }
    }
}

struct SigningPanel:View {
    @State private var confirmForget=false
    @State private var alertsBusy=false
    @State private var showAdvanced=false
    @ObservedObject private var signing=GrimoireSigning.shared
    var body:some View{
        Text("Estado de la firma").font(.headline)
        PlumpyLabel(signing.configured ? "Sesión guardada" : "Sin configurar", icon: signing.configured ? "checkmark.circle" : "info.circle").foregroundStyle(.secondary)
        if let expiry=signing.expiry {
            LabeledContent("Vencimiento de perfiles",value:expiry.formatted(date:.abbreviated,time:.shortened))
        }else{Text("Vencimiento no disponible.")}
        Text(signing.status).font(.footnote)
        Toggle("Renovación preventiva",isOn:$signing.automatic).disabled(!signing.configured || signing.running || signing.setupActive)
        Button { Task { _ = await signing.renew() } } label: {
            HStack { if signing.running { ProgressView().controlSize(.small) } else { PlumpyIcon("arrow.clockwise") }; Text(signing.running ? "Renovando…" : "Renovar ahora"); Spacer() }
                .frame(minHeight: 44).contentShape(Rectangle())
        }.disabled(!signing.configured || signing.running || signing.setupActive)
        Button { alertsBusy=true; Task { await signing.enableAlerts(); alertsBusy=false } } label: {
            HStack { if alertsBusy { ProgressView().controlSize(.small) } else { PlumpyIcon("bell") }; Text("Habilitar avisos de vencimiento"); Spacer() }.frame(minHeight: 44)
        }.disabled(alertsBusy)
        Text(signing.alertStatus).font(.footnote).foregroundStyle(.secondary)
            .task { await signing.inspectAlerts() }
        if signing.alertPermissionDenied {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            } label: { PlumpyLabel("Abrir Ajustes de notificaciones", icon: "gear") }
        }
        DisclosureGroup("Opciones avanzadas",isExpanded:$showAdvanced) {
            Button(role: .destructive) { confirmForget = true } label: { PlumpyLabel("Eliminar sesión de firma", icon: "trash") }.disabled(!signing.configured || signing.running || signing.setupActive)
        }.confirmationDialog("¿Eliminar la sesión local de firma?",isPresented:$confirmForget,titleVisibility:.visible){Button("Eliminar sesión",role:.destructive){signing.forget()}}
        Text("Configuración y sesión dentro de Grimoire; requiere LocalDevVPN y conexión válida. iOS decide cuándo ejecuta tareas en segundo plano. Si vence, recuperá con el firmador original. No se solicitan certificados nuevos ni se reinstala la app. No se guarda la contraseña.")
            .font(.caption).foregroundStyle(.secondary)
    }
}

@_silgen_name("grimoire_diagnose_states")
private func nativeDiagnoseStates(_ directory: UnsafePointer<CChar>) -> UnsafeMutablePointer<CChar>?

// Only the pairing files are copied into a protected, temporary directory.
// No Apple account, Anisette, certificate or renewal action participates.
@MainActor enum PairingStateDiagnostic {
    static func run() async -> String {
        guard let vault = GrimoireSigningVault.load(), let pair = vault["pairing.plist"] else {
            return "{\"connection\":\"pairing_missing\"}"
        }
        var files = ["pairing.plist": pair]
        for name in ["host-uuid", "device-port"] { if let data = vault[name] { files[name] = data } }
        let snapshot = files
        return await Task.detached(priority: .userInitiated) { Self.invoke(snapshot) }.value
    }
    nonisolated private static func invoke(_ files: [String: Data]) -> String {
        do {
            let fm = FileManager.default
            let root = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            var dir = root.appendingPathComponent("Grimoire-Diagnostic-\(UUID().uuidString)", isDirectory: true)
            try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication, .posixPermissions: 0o700])
            defer { try? fm.removeItem(at: dir) }
            var values = URLResourceValues(); values.isExcludedFromBackup = true
            try dir.setResourceValues(values)
            for (name, data) in files {
                let target = dir.appendingPathComponent(name)
                try data.write(to: target, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
            }
            guard let pointer = dir.path.withCString({ nativeDiagnoseStates($0) }) else { return "{\"connection\":\"engine_unavailable\"}" }
            defer { nativeFree(pointer) }
            return String(cString: pointer)
        } catch { return "{\"connection\":\"protected_storage_failed\"}" }
    }
    static func purgeAbandoned() {
        guard let root = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false),
              let contents = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return }
        for item in contents where item.lastPathComponent.hasPrefix("Grimoire-Diagnostic-") {
            try? FileManager.default.removeItem(at: item)
        }
    }
}
