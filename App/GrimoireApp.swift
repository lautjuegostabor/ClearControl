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
        if request.identifier.hasPrefix("grimoire.signing.result.") && request.content.title == "Grimoire · Firma" {
            return [.list, .banner]
        }
        if request.identifier == "grimoire.signing.warning48" || request.identifier == "grimoire.signing.warning24" {
            return [.list, .banner, .sound]
        }
        if ConnectivityBridge.isActionRequest(request) || FocusChangeBridge.isObservation(request) ||
           (request.identifier == BatteryEventState.marker && request.content.title == BatteryEventState.title) ||
           (request.identifier.hasPrefix("grimoire.appearance.") && request.content.title == "Grimoire apariencia") ||
           (request.identifier.hasPrefix("grimoire.state.snapshot.") && request.content.title == "Grimoire actualización") ||
           (request.identifier.hasPrefix("grimoire.refresh.config.") && request.content.title == "Grimoire configuración") ||
           (request.identifier.hasPrefix("grimoire.external.") && request.content.title == "Grimoire") {
            return [.list]
        }
        return []
    }
}

@main @MainActor struct GrimoireApp: App {
    init() {
        UNUserNotificationCenter.current().delegate = AppearanceNotificationDelegate.shared
        GrimoireSigningSetup.purgeAbandonedSetup()
        PairingStateDiagnostic.purgeAbandoned()
        GrimoireSigning.shared.register()
        GrimoireWidgetShortcuts.updateAppShortcutParameters()
    }
    var body: some Scene { WindowGroup { SetupView() } }
}
@MainActor
struct SetupView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var setup = GrimoireSigningSetup()
    @ObservedObject private var signing = GrimoireSigning.shared
    @State private var appearance = AppearancePreference.saved
    @State private var appearanceBusy = false
    @State private var appearanceStatus = ""
    @State private var permission = "Comprobando…"
    @State private var authorized = false
    @State private var permissionBusy = false
    @State private var helpStatus = ""
    @State private var controlStatus = ""
    @State private var copied: String?
    @State private var cleaning = false

    private enum Page: String, Hashable { case design, controls, widgets, signature, help }
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    private var background: Color { colorScheme == .dark ? Color(white: 0.07) : Color(white: 0.96) }
    private var surface: Color { colorScheme == .dark ? Color(white: 0.14) : .white }
    private var ink: Color { colorScheme == .dark ? .white : Color(white: 0.07) }
    private var inverseInk: Color { colorScheme == .dark ? Color(white: 0.07) : .white }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Grimoire").font(.system(size: 34, weight: .bold)).accessibilityAddTraits(.isHeader)
                        Spacer()
                        if let url = Bundle.main.url(forResource: "brand-frieren", withExtension: "png"),
                           let picture = UIImage(contentsOfFile: url.path) {
                            Image(uiImage: picture).resizable().interpolation(.high).scaledToFit().frame(width: 56, height: 56)
                                .accessibilityHidden(true)
                        }
                    }
                    editorialCard("Tu iPhone,\na tu manera.", subtitle: "PERSONALIZACIÓN", image: "header-home")
                    Text("Explorar").font(.headline)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        link(.design, "Diseño", "paintpalette", false, "Packs y estilos")
                        link(.controls, "Controles y atajos", "slider.horizontal.3", true, "Tus acciones")
                        link(.widgets, "Widgets", "square.grid.2x2", false, "Apariencia y permisos")
                        link(.signature, "Firma", "signature", true, "Renovación de perfiles")
                        link(.help, "Ayuda", "questionmark.circle", false, "Configuración")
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
                case .widgets: GrimoireWidgetsPage()
                case .signature: signaturePage
                case .help: helpPage
                }
            }
        }
        .font(.system(.body, design: .default))
        .tint(ink)
        .toggleStyle(GrimoireToggleStyle())
        .task { await readPermission() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                // Preserve the original activation refresh; the system may have changed outside the app.
                ControlCenter.shared.reloadAllControls()
                GrimoireSigning.shared.update()
                GrimoireSigning.shared.schedule()
                Task { await readPermission() }
            }
        }
    }

    private func header(_ name: String) -> some View {
        Text(name + ".").font(.system(size: 35, weight: .bold))
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // The JPEG is bundled byte-for-byte. Keep the displayed image at or below
    // its native pixel density instead of magnifying a portrait to screen width.
    private func editorialCard(_ title: String, subtitle: String, image: String) -> some View {
        let cardInk = colorScheme == .dark ? Color(white: 0.07) : Color.white
        let cardBackground = colorScheme == .dark ? Color(white: 0.90) : Color(white: 0.08)
        return GeometryReader { g in
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 9) {
                    Text(subtitle).font(.system(size: 10, weight: .semibold)).tracking(1.2).foregroundStyle(cardInk.opacity(0.72))
                    Text(title).font(.system(size: 23, weight: .bold)).foregroundStyle(cardInk)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    // Editorial decoration is not a button.
                }.frame(maxWidth: .infinity, alignment: .leading).padding(18)
                if let url = Bundle.main.url(forResource: image, withExtension: "jpg"),
                   let picture = UIImage(contentsOfFile: url.path) {
                    let width = min(g.size.width * 0.51, picture.size.width / max(displayScale, 1))
                    Image(uiImage: picture).resizable().interpolation(.high).scaledToFill()
                        .frame(width: width, height: g.size.height, alignment: .center).clipped()
                        .accessibilityHidden(true)
                }
            }
            .background(cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 21))
        }.frame(height: 188)
    }

    private func link(_ page: Page, _ title: String, _ symbol: String, _ dark: Bool, _ subtitle: String) -> some View {
        let darkSurface = colorScheme == .dark ? !dark : dark
        let cardInk = darkSurface ? Color.white : Color(white: 0.07)
        let cardBackground = darkSurface
            ? Color(white: colorScheme == .dark ? 0.14 : 0.10)
            : Color(white: colorScheme == .dark ? 0.90 : 1.0)
        return NavigationLink(value: page) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    PlumpyIcon(symbol, size: 31, lightInk: darkSurface)
                    Spacer()
                }
                Spacer(minLength: 4)
                Text(title).font(.system(size: 17, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                Text(subtitle).font(.caption).opacity(0.68)
            }.foregroundStyle(cardInk)
                .frame(maxWidth: .infinity, minHeight: 126, alignment: .leading)
                .padding(16)
                .background(cardBackground, in: RoundedRectangle(cornerRadius: 20))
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
                if busy { ProgressView().controlSize(.small) } else { PlumpyIcon(symbol, lightInk: colorScheme == .light) }
                Text(title).fontWeight(.medium)
                Spacer()
            }.padding(.horizontal, 14).frame(minHeight: 44).foregroundStyle(inverseInk)
                .background(ink, in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain).disabled(busy).opacity(busy ? 0.65 : 1)
    }

    private var designPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header("Diseño")
                editorialCard("Elegí tu estilo.", subtitle: "COLECCIÓN PLUMPY", image: "header-controls")
                HStack {
                    Text("Colecciones").font(.headline)
                    Spacer()
                    Text(String(format: "%02d estilos", AppearanceMode.allCases.count)).font(.caption).foregroundStyle(.secondary)
                }
                ForEach(AppearanceMode.allCases, id: \.self) { mode in
                    appearanceCard(mode)
                }
                if appearanceBusy { ProgressView("Aplicando diseño…").controlSize(.small) }
                if !appearanceStatus.isEmpty { Text(appearanceStatus).font(.footnote).foregroundStyle(.secondary) }
            }.padding(20)
        }.background(background).navigationBarTitleDisplayMode(.inline)
        .onAppear { appearance = AppearancePreference.saved }
    }

    private func appearanceCard(_ mode: AppearanceMode) -> some View {
        Button {
            guard !appearanceBusy else { return }
            appearance = mode
            applyAppearance(mode)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                if let url = Bundle.main.url(forResource: mode.previewResource, withExtension: "png"),
                   let picture = UIImage(contentsOfFile: url.path) {
                    Image(uiImage: picture).resizable().interpolation(.high).scaledToFit()
                        .frame(maxWidth: .infinity).frame(height: 224)
                        .accessibilityLabel("Colección " + mode.title)
                }
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(mode.title).font(.headline)
                        Text(mode.subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: appearance == mode ? "checkmark.circle.fill" : "circle").font(.title2)
                }
            }.foregroundStyle(ink).padding(16).frame(maxWidth: .infinity)
             .background(surface, in: RoundedRectangle(cornerRadius: 20))
             .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(appearance == mode ? ink : .clear, lineWidth: 1.4) }
        }.buttonStyle(.plain).disabled(appearanceBusy)
    }

    private var groups: [(String, [String])] {
        [("Conectividad", ["avion","airdrop","wifi","wifi_alt","datos","datos_alt","datos_router","bluetooth","hotspot","vpn"]),
         ("Pantalla", ["rotacion","nocturna","punto_blanco","oscuro"]),
         ("Sistema", ["ahorro","linterna","silencio","no_molestar"]),
         ("Acciones rápidas", ["lector_qr","qr","chatgpt","chatgpt_r2","chatgpt_taco","reloj","brillo_min","refresh_stark","refresh_fantasy","renovar_firma"])]
    }

    private var controlsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header("Controles y atajos")
                editorialCard("Tus acciones.", subtitle: "GRIMORIO", image: "header-grimoire")
                panel {
                    action("Recargar controles", symbol: "arrow.clockwise.circle") {
                        ControlCenter.shared.reloadAllControls()
                        controlStatus = "Recarga solicitada a las " + Date().formatted(date: .omitted, time: .standard) + ". No confirma los estados."
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    if !controlStatus.isEmpty { Text(controlStatus).font(.caption).foregroundStyle(.secondary) }
                    action("Consultar y actualizar estados", symbol: "arrow.clockwise") {
                        Task { @MainActor in
                            do {
                                let result = try await GlobalStateStore.run(style: colorScheme == .dark ? .dark : .light, diagnostic: true)
                                controlStatus = result.text + "\nRecarga solicitada; estados desconocidos conservados."
                            } catch { controlStatus = error.localizedDescription }
                        }
                    }
                    NavigationLink {
                        ControlSyncSettingsView()
                    } label: {
                        PlumpyLabel("Configurar sincronización", icon: "gear")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                }
                ForEach(groups, id: \.0) { group in
                    controlGroup(group)
                }
                Text("Grabar pantalla: utilizá el control de Apple.").font(.caption).foregroundStyle(.secondary)
            }.padding(20)
        }.background(background).navigationBarTitleDisplayMode(.inline)
    }

    private func controlGroup(_ group: (String, [String])) -> some View {
        panel {
            Text(group.0).font(.headline)
            ForEach(group.1.compactMap { ControlSpec.find($0) }) { spec in
                NavigationLink {
                    controlDetail(spec)
                } label: {
                    HStack {
                        PlumpyIcon(spec.off, size: 26)
                        Text(spec.name).foregroundStyle(.primary)
                        Spacer()
                        PlumpyIcon("chevron.right", size: 15).foregroundStyle(.secondary)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain)
                if spec.id != group.1.last { Divider() }
            }
        }
    }

    private func controlDetail(_ spec: ControlSpec) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(spec.name)
                panel {
                    Text(spec.isToggle ? "Interruptor" : "Acción rápida").font(.headline)
                    Text(description(spec)).font(.subheadline)
                    if !spec.requestTokens.isEmpty { Text("Códigos de Atajos").font(.headline) }
                    ForEach(spec.requestTokens, id: \.self) { token in
                        HStack {
                            Text(token).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                            Spacer()
                            Button {
                                UIPasteboard.general.string = token
                                copied = token
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                            } label: {
                                PlumpyLabel(copied == token ? "Copiado" : "Copiar", icon: copied == token ? "checkmark" : "doc.on.doc")
                                    .font(.caption)
                            }.buttonStyle(.borderless)
                        }
                    }
                    if spec.id.hasPrefix("refresh_") {
                        Text("No requiere otro atajo. Consulta las fuentes disponibles y conserva los estados sin verificar.").font(.caption).foregroundStyle(.secondary)
                    } else if spec.id == "renovar_firma" {
                        Text("En Atajos: conectá LocalDevVPN por nombre, esperá a que esté disponible, ejecutá Renovar perfiles de Grimoire y finalizá la solicitud con su identificador. No se desconecta una VPN cuyo estado previo no pueda comprobarse.").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text(spec.usesLegacyAlternation ? "Conservá la acción de alternar de tu automatización actual." : "Conservá los códigos y acciones existentes. Los sufijos _on y _off requieren activar o desactivar explícitamente.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }.padding(20)
        }.background(background).navigationBarTitleDisplayMode(.inline)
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
        case "chatgpt", "chatgpt_r2", "chatgpt_taco": return "Abre ChatGPT mediante la misma automatización existente."
        case "reloj": return "Abre la app Reloj. En tu automatización, añadí el código reloj y la acción Abrir app → Reloj."
        case "renovar_firma": return "En tu automatización de Grimoire, para el código renovar_firma, conectá explícitamente la VPN de desarrollo (no la VPN de uso general) y ejecutá Renovar perfiles de Grimoire. La acción solo confirma éxito después de releer los tres perfiles."
        case "refresh_stark", "refresh_fantasy": return "Consulta los estados disponibles sin cambiar ajustes; actualiza los controles y conserva los desconocidos."
        default: return "Cambia " + spec.name + " mediante Atajos."
        }
    }

    private var signaturePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header("Firma")
                editorialCard("Todo en orden.", subtitle: "FIRMA", image: "header-help")
                panel { SigningPanel() }
                if !signing.configured {
                    panel { GrimoireSigningSetupPanel(setup: setup) }
                } else {
                    NavigationLink {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 16) {
                                header("Configuración de firma")
                                panel { GrimoireSigningSetupPanel(setup: setup) }
                            }.padding(20)
                        }.background(background)
                    } label: { PlumpyLabel("Configurar otra sesión", icon: "person.badge.key").frame(maxWidth: .infinity, alignment: .leading) }
                    .padding(16).background(surface, in: RoundedRectangle(cornerRadius: 20))
                }
            }.padding(20)
        }.background(background).navigationBarTitleDisplayMode(.inline)
    }

    private var helpPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header("Ayuda")
                editorialCard("A tu ritmo.", subtitle: "GUÍA", image: "header-signature-crop")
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
                    Text("Activá Centro de notificaciones; desactivá tiras, sonidos y pantalla bloqueada para Grimoire. En los filtros de Atajos usá el título Grimoire. Volvé a seleccionar las acciones de esta instalación.").font(.footnote)
                }
                panel {
                    Text("Manual de configuración").font(.headline)
                    Text("Guía completa de Grimoire, con instrucciones y enlaces para configurar Atajos, controles y firma. Disponible sin conexión.").font(.subheadline).foregroundStyle(.secondary)
                    NavigationLink {
                        GrimoireManualView()
                    } label: {
                        PlumpyLabel("Abrir manual", icon: "doc.text")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }.buttonStyle(.plain)
                    Group {
                        ShareLink(item: GrimoireManualView.guide) {
                            Label("Compartir manual", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }.buttonStyle(.plain)
                    }
                }
                panel {
                    Text("Solución de problemas").font(.headline)
                    NavigationLink {
                        GrimoireDiagnosticView()
                    } label: {
                        PlumpyLabel("Diagnóstico integral", icon: "stethoscope")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    action("Reaplicar apariencia", symbol: "paintpalette", busy: appearanceBusy) { applyAppearance(appearance) }
                    if !appearanceStatus.isEmpty { Text(appearanceStatus).font(.caption).foregroundStyle(.secondary) }
                    action("Limpiar avisos de Grimoire", symbol: "bell.slash", busy: cleaning) {
                        cleaning = true
                        Task { @MainActor in
                            await ConnectivityBridge.clearDeliveredRequests()
                            await GlobalStateStore.clearMarkers()
                            helpStatus = "Limpieza solicitada a las " + Date().formatted(date: .omitted, time: .standard) + "."
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            cleaning = false
                        }
                    }
                    if !helpStatus.isEmpty { Text(helpStatus).font(.caption).foregroundStyle(.secondary) }
                }
                Link(destination: URL(string: "https://icons8.com")!) {
                    PlumpyLabel("Iconos Plumpy por Icons8", icon: "arrow.up.right")
                        .font(.caption).frame(maxWidth: .infinity, alignment: .leading)
                }.foregroundStyle(.secondary)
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
                appearance = AppearancePreference.saved
                appearanceStatus = "Cambio enviado a iOS."
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } catch {
                appearance = AppearancePreference.saved
                appearanceStatus = error.localizedDescription
            }
        }
    }
}
