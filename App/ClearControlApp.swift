import SwiftUI
import UserNotifications
import WidgetKit
import UIKit

// Foreground delivery must reach Notification Center too; keep all other
// foreground notifications at their existing default presentation behavior.
private final class AppearanceNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = AppearanceNotificationDelegate()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        let request = notification.request
        if request.identifier.hasPrefix("clearcontrol.appearance.") && request.content.title == "ClearControl apariencia" {
            return [.list]
        }
        return []
    }
}

@main @MainActor struct ClearControlApp: App {
    init() {
        UNUserNotificationCenter.current().delegate = AppearanceNotificationDelegate.shared
        ClearSignSetup.purgeAbandonedSetup()
        ClearSign.shared.register()
    }
    var body: some Scene { WindowGroup { SetupView() } }
}
@MainActor
struct SetupView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var setup = ClearSignSetup()
    @ObservedObject private var signing = ClearSign.shared
    @State private var appearance = AppearancePreference.saved
    @State private var appearanceBusy = false
    @State private var appearanceStatus = ""
    @State private var permission = "Comprobando…"
    @State private var authorized = false
    @State private var permissionBusy = false
    @State private var helpStatus = ""
    @State private var controlStatus = ""
    @State private var refreshBusy = false
    @State private var copied: String?
    @State private var cleaning = false

    private enum Page: String, Hashable { case design, controls, signature, help }
    @Environment(\.colorScheme) private var colorScheme
    private var background: Color { colorScheme == .dark ? Color(red: 0.10, green: 0.11, blue: 0.13) : Color(red: 0.96, green: 0.94, blue: 0.92) }
    private var surface: Color { colorScheme == .dark ? Color(red: 0.16, green: 0.17, blue: 0.19) : Color(red: 0.99, green: 0.98, blue: 0.97) }
    private let pink = Color(red: 0.94, green: 0.80, blue: 0.82)
    private let blue = Color(red: 0.79, green: 0.85, blue: 0.96)
    private let yellow = Color(red: 0.96, green: 0.89, blue: 0.70)
    private let mint = Color(red: 0.77, green: 0.89, blue: 0.83)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header("ClearControl", "クリアコントロール", image: "header-home")
                    VStack(spacing: 10) {
                        link(.design, "Diseño", "デザイン", "paintpalette.fill", pink)
                        link(.controls, "Controles y atajos", "操作とショートカット", "slider.horizontal.3", blue)
                        link(.signature, "Firma", "署名", "signature", yellow)
                        link(.help, "Ayuda", "ヘルプ", "questionmark.circle.fill", mint)
                    }
                    Text("Versión " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""))
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(20)
            }
            .background(background)
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .design: designPage
                case .controls: controlsPage
                case .signature: signaturePage
                case .help: helpPage
                }
            }
        }
        .font(.system(.body, design: .rounded))
        .task { await readPermission() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                // Preserve the original activation refresh; the system may have changed outside the app.
                ControlCenter.shared.reloadAllControls()
                ClearSign.shared.update()
                ClearSign.shared.schedule()
                Task { await readPermission() }
            }
        }
    }

    private func header(_ name: String, _ japanese: String, image: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let image, let url = Bundle.main.url(forResource: image, withExtension: "jpg"),
               let picture = UIImage(contentsOfFile: url.path) {
                GeometryReader { g in
                    Image(uiImage: picture).resizable().scaledToFill()
                        .frame(width: g.size.width, height: g.size.height).clipped()
                }.frame(height: 218).clipShape(RoundedRectangle(cornerRadius: 22))
                    .accessibilityHidden(true)
            }
            Text(name).font(.system(size: 33, weight: .semibold, design: .rounded))
                .accessibilityAddTraits(.isHeader)
            Text(japanese).font(.subheadline).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func link(_ page: Page, _ title: String, _ subtitle: String, _ symbol: String, _ color: Color) -> some View {
        NavigationLink(value: page) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Color(red: 0.18, green: 0.22, blue: 0.27))
                    .frame(width: 48, height: 48)
                    .background(color, in: RoundedRectangle(cornerRadius: 15))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }.padding(13).background(surface, in: RoundedRectangle(cornerRadius: 20))
        }.buttonStyle(.plain)
    }

    private func panel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16).background(surface, in: RoundedRectangle(cornerRadius: 20))
    }

    private func action(_ title: String, symbol: String, busy: Bool = false, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack {
                if busy { ProgressView().controlSize(.small) } else { Image(systemName: symbol) }
                Text(title).fontWeight(.medium)
                Spacer()
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.borderless).disabled(busy)
    }

    private var designPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header("Diseño", "デザイン")
                panel {
                    Text("Apariencia").font(.headline)
                    Picker("Tinte", selection: $appearance) {
                        ForEach(AppearanceMode.allCases, id: \.self) { mode in Text(mode.title).tag(mode) }
                    }.pickerStyle(.segmented)
                        .disabled(appearanceBusy)
                        .onChange(of: appearance) { _, mode in
                            if mode != AppearancePreference.saved { applyAppearance(mode) }
                        }
                    if appearanceBusy { ProgressView("Aplicando…").controlSize(.small) }
                    if !appearanceStatus.isEmpty { Text(appearanceStatus).font(.footnote).foregroundStyle(.secondary) }
                    Text("Modifica el tinte de los controles activos; no cambia sus tamaños.").font(.caption).foregroundStyle(.secondary)
                }
                panel {
                    Text("Vista previa").font(.headline)
                    if let url = Bundle.main.url(forResource: appearance == .pastel ? "preview-pastel" : "preview-negro", withExtension: "png"),
                       let image = UIImage(contentsOfFile: url.path) {
                        Image(uiImage: image).resizable().scaledToFit()
                            .frame(maxWidth: .infinity)
                            .accessibilityLabel("Vista previa de los controles en modo " + appearance.title)
                    } else {
                        Label("Vista previa no disponible", systemImage: "exclamationmark.circle")
                            .foregroundStyle(.secondary)
                    }
                    Text("Referencia visual de los símbolos; iOS controla el tinte final en el Centro de Control.").font(.caption).foregroundStyle(.secondary)
                }
                panel {
                    Text("Packs").font(.headline)
                    HStack {
                        Image(systemName: "square.grid.2x2.fill").foregroundStyle(.secondary)
                        Text("Plumpy")
                        Spacer()
                        Label("Actual", systemImage: "checkmark").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }.padding(20)
        }.background(background).navigationBarTitleDisplayMode(.inline)
    }

    private var groups: [(String, [String])] {
        [("Conectividad", ["avion","airdrop","wifi","datos","bluetooth","hotspot","vpn"]),
         ("Pantalla", ["rotacion","nocturna","punto_blanco","oscuro"]),
         ("Sistema", ["ahorro","linterna","silencio","no_molestar"]),
         ("Acciones rápidas", ["lector_qr","qr","chatgpt","brillo_min"])]
    }

    private var controlsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header("Controles y atajos", "操作とショートカット", image: "header-controls")
                panel {
                    action("Actualizar controles", symbol: "arrow.clockwise.circle", busy: refreshBusy) {
                        refreshBusy = true
                        Task { @MainActor in
                            defer { refreshBusy = false }
                            let report = await RefreshAllControlsService.run()
                            let battery = report.charging.map { $0 ? "Conectado" : "Desconectado" } ?? "Sin lectura"
                            let published = report.charging != nil && !report.batteryEventPublished ? " No se pudo publicar el estado del cargador." : ""
                            controlStatus = "Bajo consumo: " + (report.lowPower ? "Activado" : "Desactivado") + ". Cargador: " + battery + "." + published + " Recarga solicitada; los demás ajustes no se confirmaron."
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                    }
                    if !controlStatus.isEmpty { Text(controlStatus).font(.caption).foregroundStyle(.secondary) }
                }
                ForEach(groups, id: \.0) { group in
                    panel {
                        Text(group.0).font(.headline)
                        ForEach(group.1.compactMap { ControlSpec.find($0) }) { spec in
                            NavigationLink {
                                controlDetail(spec)
                            } label: {
                                HStack {
                                    Text(spec.name).foregroundStyle(.primary)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                                }.frame(minHeight: 44).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            if spec.id != group.1.last { Divider() }
                        }
                    }
                }
                Text("Grabar pantalla: utilizá el control de Apple.").font(.caption).foregroundStyle(.secondary)
            }.padding(20)
        }.background(background).navigationBarTitleDisplayMode(.inline)
    }

    private func controlDetail(_ spec: ControlSpec) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(spec.name, japaneseName(spec.id))
                panel {
                    Text(spec.isToggle ? "Interruptor" : "Acción rápida").font(.headline)
                    Text(description(spec)).font(.subheadline)
                    Text("Códigos de Atajos").font(.headline)
                    ForEach(spec.requestTokens, id: \.self) { token in
                        HStack {
                            Text(token).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                            Spacer()
                            Button {
                                UIPasteboard.general.string = token
                                copied = token
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                            } label: {
                                Label(copied == token ? "Copiado" : "Copiar", systemImage: copied == token ? "checkmark" : "doc.on.doc")
                                    .font(.caption)
                            }.buttonStyle(.borderless)
                        }
                    }
                    Text(spec.usesLegacyAlternation ? "Conservá la acción de alternar de tu automatización actual." : "Conservá los códigos y acciones existentes. Los sufijos _on y _off requieren activar o desactivar explícitamente.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.padding(20)
        }.background(background).navigationBarTitleDisplayMode(.inline)
    }

    private func japaneseName(_ id: String) -> String {
        switch id {
        case "avion": return "機内モード"
        case "airdrop": return "受信設定"
        case "wifi": return "ワイファイ"
        case "datos": return "モバイルデータ"
        case "bluetooth": return "ブルートゥース"
        case "hotspot": return "インターネット共有"
        case "vpn": return "仮想プライベートネットワーク"
        case "linterna": return "懐中電灯"
        case "rotacion": return "画面の回転ロック"
        case "ahorro": return "低電力モード"
        case "nocturna": return "ナイトシフト"
        case "punto_blanco": return "ホワイトポイント"
        case "oscuro": return "ダークモード"
        case "silencio": return "消音モード"
        case "no_molestar": return "おやすみモード"
        case "qr", "lector_qr": return "コード読み取り"
        case "brillo_min": return "最小の明るさ"
        case "chatgpt": return "チャットGPT"
        default: return "操作"
        }
    }

    private func description(_ spec: ControlSpec) -> String {
        switch spec.id {
        case "airdrop": return "Cambia la recepción entre Todos durante 10 minutos y Recepción desactivada."
        case "ahorro": return "Cambia el modo de bajo consumo y muestra el indicador de carga."
        case "nocturna": return "Activa o desactiva Night Shift."
        case "punto_blanco": return "Activa o desactiva Reducir punto blanco."
        case "silencio": return "Cambia el modo silencio; no modifica el volumen multimedia."
        case "qr", "lector_qr": return "Abre el lector QR. En Atajos, finalizá la solicitud antes de abrir el lector."
        case "brillo_min": return "Establece el brillo al 0 %."
        case "chatgpt": return "Abre ChatGPT mediante la automatización."
        default: return "Cambia " + spec.name + " mediante Atajos."
        }
    }

    private var signaturePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header("Firma", "署名", image: "header-signature")
                panel { SigningPanel() }
                if !signing.configured {
                    panel { ClearSignSetupPanel(setup: setup) }
                } else {
                    NavigationLink {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 16) {
                                header("Configuración de firma", "署名設定")
                                panel { ClearSignSetupPanel(setup: setup) }
                            }.padding(20)
                        }.background(background)
                    } label: { Label("Configurar otra sesión", systemImage: "person.badge.key").frame(maxWidth: .infinity, alignment: .leading) }
                    .padding(16).background(surface, in: RoundedRectangle(cornerRadius: 20))
                }
            }.padding(20)
        }.background(background).navigationBarTitleDisplayMode(.inline)
    }

    private var helpPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header("Ayuda", "ヘルプ")
                panel {
                    Text("Permisos").font(.headline)
                    LabeledContent("Notificaciones", value: permission)
                    if !authorized {
                        action("Autorizar notificaciones", symbol: "bell", busy: permissionBusy) {
                            permissionBusy = true
                            Task { @MainActor in
                                defer { permissionBusy = false }
                                do { _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert]); await readPermission() }
                                catch { permission = error.localizedDescription }
                            }
                        }
                    }
                    action("Abrir Ajustes", symbol: "gear") {
                        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                        UIApplication.shared.open(url) { ok in
                            if !ok { Task { @MainActor in helpStatus = "No se pudo abrir Ajustes." } }
                        }
                    }
                    Text("Activá Centro de notificaciones; desactivá tiras, sonidos y pantalla bloqueada para ClearControl.").font(.footnote)
                }
                panel {
                    Text("Automatizaciones").font(.headline)
                    Text("Conservá las automatizaciones actuales. Los códigos están en la ficha de cada control. No dupliques las acciones.")
                    Text("Para finalizar una solicitud, usá el mensaje como código y el subtítulo como identificador. Salvo en QR, esta confirmación es opcional.")
                    Text("QR y Lector QR: ejecutá Finalizar solicitud ClearControl con mensaje y subtítulo antes de abrir el lector.")
                    Text("Cargador: dos automatizaciones, conectado y desconectado, que ejecuten inmediatamente Establecer carga de batería ClearControl con Sí y No respectivamente.")
                }
                panel {
                    Text("Solución de problemas").font(.headline)
                    action("Reaplicar apariencia", symbol: "paintpalette", busy: appearanceBusy) { applyAppearance(appearance) }
                    if !appearanceStatus.isEmpty { Text(appearanceStatus).font(.caption).foregroundStyle(.secondary) }
                    action("Limpiar avisos de ClearControl", symbol: "bell.slash", busy: cleaning) {
                        cleaning = true
                        Task { @MainActor in
                            await ConnectivityBridge.clearDeliveredRequests()
                            helpStatus = "Limpieza solicitada a las " + Date().formatted(date: .omitted, time: .standard) + "."
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            cleaning = false
                        }
                    }
                    if !helpStatus.isEmpty { Text(helpStatus).font(.caption).foregroundStyle(.secondary) }
                }
            }.padding(20)
        }.background(background).navigationBarTitleDisplayMode(.inline)
    }

    private func readPermission() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorized = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        switch settings.authorizationStatus {
        case .authorized: permission = "Autorizadas"
        case .provisional: permission = "Provisionales"
        case .denied: permission = "Denegadas"
        case .notDetermined: permission = "Sin solicitar"
        default: permission = "Estado no disponible"
        }
    }
    private func applyAppearance(_ mode: AppearanceMode) {
        guard !appearanceBusy else { return }
        appearanceBusy = true
        appearanceStatus = "Aplicando…"
        Task { @MainActor in
            defer { appearanceBusy = false }
            do {
                try await AppearancePreference.apply(mode)
                appearanceStatus = "Cambio enviado a iOS."
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } catch {
                appearance = AppearancePreference.saved
                appearanceStatus = error.localizedDescription
            }
        }
    }
}
