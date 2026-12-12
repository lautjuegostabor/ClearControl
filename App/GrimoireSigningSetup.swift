import Foundation
import SwiftUI
import UIKit
import UserNotifications

@_silgen_name("grimoire_signing_setup_pair") private func setupPair(_ path: UnsafePointer<CChar>) -> Bool
@_silgen_name("grimoire_signing_setup_verify") private func setupVerify(_ path: UnsafePointer<CChar>) -> Bool
@_silgen_name("grimoire_signing_setup_auth") private func setupAuth(_ path: UnsafePointer<CChar>, _ email: UnsafePointer<CChar>, _ password: UnsafePointer<CChar>, _ server: UnsafePointer<CChar>) -> Bool
@_silgen_name("grimoire_signing_setup_poll") private func setupPoll() -> UnsafeMutablePointer<CChar>?
@_silgen_name("grimoire_signing_setup_code") private func setupCode(_ code: UnsafePointer<CChar>) -> Bool
@_silgen_name("grimoire_signing_setup_cancel") private func setupCancel()
@_silgen_name("grimoire_signing_free") private func setupFree(_ ptr: UnsafeMutablePointer<CChar>)

private struct SetupSnapshot: Decodable {
    let phase: String
    let code: String?
    let kind: String?
    let port: Int32?
    let identifier: String?
    let txt: [String: String]?
}

@MainActor final class GrimoireSigningSetup: NSObject, ObservableObject, NetServiceDelegate {
    @Published private(set) var status = "Configuración independiente · experimental"
    @Published private(set) var running = false
    @Published private(set) var paired = false
    @Published private(set) var verified = false
    @Published private(set) var pairCode: String?
    @Published private(set) var needsCode = false
    @Published private(set) var notified = false
    private var service: NetService?
    private var directory: URL?
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    private var pollTask: Task<Void, Never>?
    private var lastPhase = ""
    private var stopping = false
    private let notificationID = "grimoire.signing.setup.pairing-code"
    static let providers = ["https://new.ani.sidestore.io", "https://mac-ani.jkcoxson.com", "https://ani.iloader.app"]

    static func purgeAbandonedSetup() {
        guard let root = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false) else { return }
        try? FileManager.default.removeItem(at: root.appendingPathComponent("GrimoireSigning-Setup", isDirectory: true))
    }
    private func prepare() throws -> URL {
        if let directory { return directory }
        let fm = FileManager.default
        let root = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        var url = root.appendingPathComponent("GrimoireSigning-Setup", isDirectory: true)
        if fm.fileExists(atPath: url.path) { try fm.removeItem(at: url) }
        try fm.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication, .posixPermissions: 0o700])
        var values = URLResourceValues(); values.isExcludedFromBackup = true; try url.setResourceValues(values)
        directory = url
        return url
    }
    private func removeStaging() {
        if let directory { try? FileManager.default.removeItem(at: directory) }
        directory = nil; paired = false; verified = false
    }
    func enablePairNotification() async {
        notified = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        status = notified ? "Aviso del código autorizado." : "Aviso no autorizado. Revisá Ajustes."
    }
    func beginPair() {
        guard !running else { return }
        do {
            removeStaging()
            GrimoireSigning.shared.setSetupActive(true)
            let d = try prepare()
            launch(d.path.withCString { setupPair($0) }, text: "Preparando emparejamiento local…", pairing: true)
        } catch { GrimoireSigning.shared.setSetupActive(false); status = "No se pudo preparar el almacenamiento local protegido." }
    }
    func verify() {
        guard paired, !running, let directory else { return }
        launch(directory.path.withCString { setupVerify($0) }, text: "Comprobando con LocalDevVPN…", pairing: false)
    }
    func authenticate(email: String, password: String, server: String) {
        guard verified, !running, let directory, Self.providers.contains(server), !email.isEmpty, !password.isEmpty else { return }
        // Credentials only go into the explicitly initiated native operation. Never persist the password.
        let ok = directory.path.withCString { d in email.withCString { e in password.withCString { p in server.withCString { s in setupAuth(d,e,p,s) } } } }
        launch(ok, text: "Autenticando en una sola ruta…", pairing: false)
    }
    func submit(_ code: String) -> Bool {
        guard needsCode, code.count == 6 else { status = "Ingresá seis dígitos."; return false }
        if code.withCString({ setupCode($0) }) { needsCode = false; status = "Verificando el código una sola vez…"; return true }
        status = "El motor no aceptó el código."; return false
    }
    private func launch(_ ok: Bool, text: String, pairing: Bool) {
        guard ok else { if pairing { GrimoireSigning.shared.setSetupActive(false) }; status = "El motor está ocupado o no pudo iniciar. No se reintentó."; return }
        running = true; stopping = false; needsCode = false; pairCode = nil; lastPhase = ""; status = text
        if pairing {
            backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Emparejamiento de Grimoire autorizado") { [weak self] in
                Task { @MainActor in self?.cancel() }
            }
        }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.running else { return }
                self.poll()
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }
    }
    func cancel() {
        guard running else { removeStaging(); GrimoireSigning.shared.setSetupActive(false); status = "Configuración cancelada."; return }
        stopping = true; setupCancel(); stopNetwork(); status = "Cancelando…"
    }
    private func stopNetwork() {
        service?.stop(); service = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notificationID])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [notificationID])
        if backgroundTask != .invalid { UIApplication.shared.endBackgroundTask(backgroundTask); backgroundTask = .invalid }
    }
    private func finish(_ text: String) {
        stopNetwork(); running = false; pairCode = nil; needsCode = false; pollTask?.cancel(); pollTask = nil; status = text
    }
    private func poll() {
        guard let p = setupPoll() else { return }; defer { setupFree(p) }
        guard let snapshot = try? JSONDecoder().decode(SetupSnapshot.self, from: Data(String(cString: p).utf8)) else { return }
        guard snapshot.phase != lastPhase else { return }; lastPhase = snapshot.phase
        if stopping && snapshot.phase != "error" && snapshot.phase != "paired" && snapshot.phase != "verified" && snapshot.phase != "authenticated" { return }
        if stopping { removeStaging(); GrimoireSigning.shared.setSetupActive(false); finish("Configuración cancelada. No se guardó una nueva sesión."); return }
        switch snapshot.phase {
        case "advertise":
            guard let port = snapshot.port, let id = snapshot.identifier, let txt = snapshot.txt, port > 0 else { cancel(); return }
            let s = NetService(domain: "local.", type: "_remotepairing-pairable-host._tcp.", name: id, port: port)
            s.delegate = self; s.setTXTRecord(NetService.data(fromTXTRecord: txt.mapValues { Data($0.utf8) })); service = s; s.publish()
        case "pairCode":
            pairCode = snapshot.code; status = "Ingresá el código en la solicitud de emparejamiento de iOS."
            if notified, let code = pairCode {
                let content = UNMutableNotificationContent(); content.title = "Grimoire · emparejamiento"; content.body = "Código local: " + code
                content.sound = .default
                UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: notificationID, content: content, trigger: nil), withCompletionHandler: nil)
            }
        case "paired": paired = true; verified = false; finish("Emparejamiento recibido. Conectá LocalDevVPN y comprobalo.")
        case "verified": verified = true; finish("Emparejamiento comprobado. Podés configurar la cuenta de firma.")
        case "twoFactor": needsCode = true; status = snapshot.kind == "sms" ? "Apple solicita el código SMS. Un único intento." : "Apple solicita el código de dispositivo de confianza. Un único intento."
        case "authenticating": needsCode = false; status = "Autenticación en curso. Sin rotación de servidores."
        case "authenticated":
            guard let directory else { GrimoireSigning.shared.setSetupActive(false); finish("No se encontró la sesión local."); return }
            // Existing private Keychain path performs validation and saves only allowed files.
            let saved = GrimoireSigning.shared.importSession(directory, fromSetup: true)
            GrimoireSigning.shared.setSetupActive(false)
            removeStaging(); finish(saved ? "Sesión guardada localmente. Falta comprobar una renovación manual." : "No se pudo guardar la sesión. No se reintentó.")
        case "error":
            let c = snapshot.code ?? "engine_unavailable"
            if !paired || c == "authentication_stopped" { removeStaging(); GrimoireSigning.shared.setSetupActive(false) }
            finish("Operación detenida: \(c). No se reintentó automáticamente.")
        default: break
        }
    }
    func netServiceDidPublish(_ sender: NetService) { status = "Anuncio local publicado. En Ajustes, aprobá el emparejamiento en Modo de desarrollador." }
    func netService(_ sender: NetService, didNotPublish errorDict: [String: NSNumber]) { cancel(); status = "iOS no permitió publicar el anuncio. Revisá el permiso de red local." }
}

struct GrimoireSigningSetupPanel: View {
    @ObservedObject var setup: GrimoireSigningSetup
    @ObservedObject private var signing = GrimoireSigning.shared
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @State private var server = GrimoireSigningSetup.providers[0]
    @State private var consent = false
    var body: some View {
        Text("Configurar firma").font(.headline)
        if setup.running { ProgressView().controlSize(.small) }
        Text(setup.status).font(.footnote)
        if !setup.notified { Button { Task { await setup.enablePairNotification() } } label: { PlumpyLabel("Permitir aviso del código local", icon: "bell") }.disabled(setup.running) }
        Button { setup.beginPair() } label: { PlumpyLabel("Crear emparejamiento propio", icon: "person.badge.key") }.disabled(setup.running || signing.running || signing.automatic)
        if let c = setup.pairCode { Text(c).font(.title.monospacedDigit()).privacySensitive() }
        Button { setup.verify() } label: { PlumpyLabel("Comprobar emparejamiento", icon: "checkmark") }.disabled(!setup.paired || setup.running)
        if setup.verified && !setup.running {
            Text("Autenticación directa con Apple mediante SRP y el proveedor Anisette seleccionado. La contraseña no se guarda ni se envía al proveedor Anisette. Si Apple rechaza el acceso, no repitas inmediatamente.").font(.caption)
            Picker("Servidor Anisette", selection: $server) { ForEach(GrimoireSigningSetup.providers, id: \.self) { Text($0).tag($0) } }
            TextField("Cuenta Apple", text: $email).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.emailAddress)
            SecureField("Contraseña (solo en este iPhone)", text: $password)
            Toggle("Autorizo un intento en esta ruta", isOn: $consent)
            Button {
                setup.authenticate(email: email, password: password, server: server); password = ""; email = ""; consent = false
            } label: { PlumpyLabel("Iniciar sesión", icon: "person.badge.key") }.disabled(!consent || email.isEmpty || password.isEmpty || signing.running || signing.automatic)
        }
        if setup.needsCode {
            SecureField("Código de seis dígitos", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode)
            Button { if setup.submit(code) { code = "" } } label: { PlumpyLabel("Verificar código", icon: "checkmark") }.disabled(code.count != 6)
        }
        if setup.running || setup.paired || signing.setupActive {
            Button(role: .cancel) { setup.cancel(); email = ""; password = ""; code = ""; consent = false } label: { PlumpyLabel("Cancelar configuración", icon: "xmark") }
        }
    }
}
