import Foundation

struct ControlSpec: Identifiable {
    let id: String
    let name: String
    let kind: String
    let on: String?
    let off: String
    let token: String
    let isToggle: Bool
    static let all: [Self] = [
        .init(id: "avion", name: "Modo Avión", kind: "com.grimoire.app.avion", on: "cc_avion_on", off: "cc_avion_off", token: "avion", isToggle: true),
        .init(id: "airdrop", name: "AirDrop", kind: "com.grimoire.app.airdrop", on: "cc_airdrop_on", off: "cc_airdrop_off", token: "airdrop", isToggle: true),
        .init(id: "wifi", name: "Wi-Fi", kind: "com.grimoire.app.wifi.plumpy.native.v1", on: "cc_wifi_on", off: "cc_wifi_off", token: "wifi", isToggle: true),
        .init(id: "datos", name: "Datos móviles", kind: "com.grimoire.app.data", on: "cc_datos_on", off: "cc_datos_off", token: "datos", isToggle: true),
        .init(id: "bluetooth", name: "Bluetooth", kind: "com.grimoire.app.bluetooth", on: "cc_bluetooth_on", off: "cc_bluetooth_off", token: "bluetooth", isToggle: true),
        .init(id: "hotspot", name: "Compartir internet", kind: "com.grimoire.app.hotspot", on: "cc_hotspot_on", off: "cc_hotspot_off", token: "hotspot", isToggle: true),
        .init(id: "vpn", name: "VPN", kind: "com.grimoire.app.vpn", on: "cc_vpn_on", off: "cc_vpn_off", token: "vpn", isToggle: true),
        .init(id: "linterna", name: "Linterna", kind: "com.grimoire.app.linterna", on: "cc_linterna_on", off: "cc_linterna_off", token: "linterna", isToggle: true),
        .init(id: "rotacion", name: "Bloquear rotación", kind: "com.grimoire.app.orientacion", on: "cc_rotacion_on", off: "cc_rotacion_off", token: "orientacion", isToggle: true),
        .init(id: "ahorro", name: "Ahorro de batería", kind: "com.grimoire.app.ahorro", on: "cc_ahorro_on", off: "cc_ahorro_off", token: "ahorro", isToggle: true),
        .init(id: "nocturna", name: "Luz nocturna", kind: "com.grimoire.app.nocturna", on: "cc_nocturna_on", off: "cc_nocturna_off", token: "nocturna", isToggle: true),
        .init(id: "grabacion", name: "Grabar pantalla", kind: "com.grimoire.app.grabacion", on: "cc_grabacion_on", off: "cc_grabacion_off", token: "grabacion", isToggle: true),
        .init(id: "lector_qr", name: "Lector QR", kind: "com.grimoire.app.lector_qr", on: nil, off: "cc_lector_qr_button", token: "lector_qr", isToggle: false),
        .init(id: "punto_blanco", name: "Bajar brillo", kind: "com.grimoire.app.punto_blanco", on: "cc_punto_blanco_on", off: "cc_punto_blanco_off", token: "punto_blanco", isToggle: true),
        .init(id: "oscuro", name: "Modo oscuro", kind: "com.grimoire.app.oscuro", on: "cc_oscuro_on", off: "cc_oscuro_off", token: "oscuro", isToggle: true),
        .init(id: "silencio", name: "Modo de Volumen", kind: "com.grimoire.app.silencio", on: "cc_silencio_on", off: "cc_silencio_off", token: "silencio", isToggle: true),
        .init(id: "brillo_min", name: "Brillo al mínimo", kind: "com.grimoire.app.brillo_min", on: nil, off: "cc_brillo_min_button", token: "brillo_min", isToggle: false),
        .init(id: "no_molestar", name: "No molestar", kind: "com.grimoire.app.no_molestar", on: "cc_no_molestar_on", off: "cc_no_molestar_off", token: "no_molestar", isToggle: true),
        .init(id: "chatgpt", name: "ChatGPT", kind: "com.grimoire.app.chatgpt", on: nil, off: "cc_chatgpt_button", token: "chatgpt", isToggle: false),
        .init(id: "qr", name: "QR", kind: "com.grimoire.app.qr", on: nil, off: "cc_qr_button", token: "qr", isToggle: false),
        .init(id: "chatgpt_r2", name: "ChatGPT · R2-D2", kind: "com.grimoire.app.chatgpt_r2", on: nil, off: "cc_chatgpt_r2_button_v2", token: "chatgpt", isToggle: false),
        .init(id: "refresh_stark", name: "Actualizar · House Stark", kind: "com.grimoire.app.refresh_stark", on: nil, off: "cc_refresh_stark_button", token: "refresh_stark", isToggle: false),
        .init(id: "refresh_fantasy", name: "Actualizar · Fantasy", kind: "com.grimoire.app.refresh_fantasy", on: nil, off: "cc_refresh_fantasy_button", token: "refresh_fantasy", isToggle: false),
        .init(id: "datos_alt", name: "Datos móviles", kind: "com.grimoire.app.datos_alt", on: "cc_datos_alt_on", off: "cc_datos_alt_off", token: "datos", isToggle: true),
        .init(id: "wifi_alt", name: "Wi-Fi", kind: "com.grimoire.app.wifi_alt", on: "cc_wifi_alt_on", off: "cc_wifi_alt_off", token: "wifi", isToggle: true),
        .init(id: "chatgpt_taco", name: "ChatGPT", kind: "com.grimoire.app.chatgpt_taco", on: nil, off: "cc_chatgpt_taco_off", token: "chatgpt", isToggle: false),
        .init(id: "reloj", name: "Reloj", kind: "com.grimoire.app.reloj", on: nil, off: "cc_reloj_off", token: "reloj", isToggle: false),
        .init(id: "datos_router", name: "Datos móviles", kind: "com.grimoire.app.datos_router", on: "cc_datos_router_on", off: "cc_datos_router_off", token: "datos", isToggle: true),
        .init(id: "renovar_firma", name: "Renovar firma", kind: "com.grimoire.app.renovar_firma", on: nil, off: "cc_renew_signing_button", token: "renovar_firma", isToggle: false),
    ]
    static func find(_ id: String) -> Self? { all.first { $0.id == id } }
    static func spec(_ id: String) -> Self { all.first { $0.id == id }! }
    var stateID: String {
        switch id {
        case "wifi_alt": return "wifi"
        case "datos_alt", "datos_router": return "datos"
        default: return id
        }
    }
    var usesLegacyAlternation: Bool { ["wifi", "datos", "bluetooth", "avion", "linterna", "rotacion", "hotspot"].contains(stateID) }
    func request(_ value: Bool) -> String {
        usesLegacyAlternation ? token : token + (value ? "_on" : "_off")
    }
    var requestTokens: [String] {
        if id.hasPrefix("refresh_") { return [] }
        return isToggle ? Array(Set([request(false), request(true)])).sorted() : [token]
    }
    static var allowedTokens: Set<String> { Set(all.flatMap { $0.requestTokens }) }
    static func kinds(for token: String) -> [String] { all.filter { $0.requestTokens.contains(token) }.map(\.kind) }
    static func kind(for token: String) -> String? { kinds(for: token).first }
}
