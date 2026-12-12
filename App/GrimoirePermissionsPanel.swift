import SwiftUI
import UIKit
import UserNotifications
import CoreLocation
import CoreBluetooth
import Photos
import EventKit
import WidgetKit

private final class PermissionBluetoothObserver: NSObject, CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {}
}

/// The only permission setup UI. Never request permissions from a timeline.
@MainActor struct GrimoirePermissionsPanel: View {
    @Environment(\.scenePhase) private var phase
    @State private var location = CLLocationManager()
    @State private var calendar = EKEventStore()
    @State private var bluetoothObserver = PermissionBluetoothObserver()
    @State private var bluetooth: CBCentralManager?
    @State private var notifications: UNAuthorizationStatus = .notDetermined
    @State private var busy = false
    @State private var message = ""
    @State private var rows: [String] = []

    private static func label(_ value: Int, granted: [Int], limited: [Int] = [], denied: [Int], restricted: [Int] = [], pending: Int = 0) -> String {
        if granted.contains(value) { return "Autorizado" }
        if limited.contains(value) { return "Limitado" }
        if denied.contains(value) { return "Denegado" }
        if restricted.contains(value) { return "Restringido" }
        return value == pending ? "Sin solicitar" : "No disponible"
    }
    private var current: [String] {
        [
            Self.label(notifications.rawValue, granted: [2], limited: [3,4], denied: [1]),
            Self.label(Int(location.authorizationStatus.rawValue), granted: [3,4], denied: [2], restricted: [1]),
            Self.label(PHPhotoLibrary.authorizationStatus(for: .readWrite).rawValue, granted: [3], limited: [4], denied: [2], restricted: [1]),
            calendarLabel,
            Self.label(Int(CBCentralManager.authorization.rawValue), granted: [3], denied: [2], restricted: [1])
        ]
    }
    private var calendarLabel: String {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: return "Autorizado"
        case .writeOnly: return "Solo escritura"
        case .notDetermined: return "Sin solicitar"
        case .denied: return "Denegado"
        case .restricted: return "Restringido"
        default: return "No disponible"
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Permisos").font(.headline)
            let names = ["Notificaciones", "Ubicación", "Fotografías", "Calendario", "Bluetooth"]
            ForEach(Array(names.enumerated()), id: \.offset) { index, name in
                LabeledContent(name, value: rows.indices.contains(index) ? rows[index] : "Consultando…")
            }
            LabeledContent("Red local", value: "Al configurar firma")
            Text("Concedé únicamente los permisos que quieras utilizar. El acceso a red local se solicita durante el emparejamiento real; iOS no permite consultar su autorización directamente.")
                .font(.caption).foregroundStyle(.secondary)
            Button {
                Task { await requestAll() }
            } label: {
                PlumpyLabel(busy ? "Configurando…" : "Configurar permisos", icon: "checkmark.circle")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }.buttonStyle(.borderedProminent).disabled(busy)
            Button {
                guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                UIApplication.shared.open(url) { ok in
                    if !ok { Task { @MainActor in message = "No se pudieron abrir Ajustes." } }
                }
            } label: {
                PlumpyLabel("Abrir Ajustes de Grimoire", icon: "gear")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }.buttonStyle(.bordered).disabled(busy)
            if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.secondary) }
            Text("Para los controles, activá Centro de notificaciones y desactivá tiras, sonidos y pantalla bloqueada. Elegí acceso completo a Fotos y Calendario si usás álbumes o Hello.")
                .font(.footnote)
        }
        .task { await refresh() }
        .onChange(of: phase) { _, value in
            if value == .active && !busy { Task { await refresh() } }
        }
    }
    private func refresh() async {
        notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        let latest = current
        if !rows.isEmpty && rows != latest {
            WidgetCenter.shared.invalidateConfigurationRecommendations()
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
        }
        rows = latest
    }
    // Wait for each system dialog to finish before requesting another one.
    // If the system never answers, stop rather than stacking permission prompts.
    private func waitForDecision(_ resolved: () -> Bool) async -> Bool {
        for _ in 0..<240 {
            if resolved() { return true }
            if Task.isCancelled { return false }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return resolved()
    }
    private func requestAll() async {
        guard !busy else { return }
        busy = true
        message = ""
        defer { busy = false; bluetooth = nil }
        await refresh()
        do {
            if notifications == .notDetermined {
                _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
            }
            if location.authorizationStatus == .notDetermined {
                location.requestWhenInUseAuthorization()
                guard await waitForDecision({ location.authorizationStatus != .notDetermined }) else {
                    message = "Ubicación pendiente. Volvé a configurar permisos cuando termine el diálogo."
                    await refresh(); return
                }
            }
            if PHPhotoLibrary.authorizationStatus(for: .readWrite) == .notDetermined {
                _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            }
            let access = EKEventStore.authorizationStatus(for: .event)
            if access == .notDetermined || access == .writeOnly {
                _ = try await calendar.requestFullAccessToEvents()
            }
            if CBCentralManager.authorization == .notDetermined {
                bluetooth = CBCentralManager(delegate: bluetoothObserver, queue: .main,
                    options: [CBCentralManagerOptionShowPowerAlertKey: false])
                guard await waitForDecision({ CBCentralManager.authorization != .notDetermined }) else {
                    message = "Bluetooth pendiente. Podés continuar desde Ajustes."
                    await refresh(); return
                }
            }
            message = "Permisos consultados. Los denegados o limitados se gestionan desde Ajustes."
        } catch {
            message = "La configuración se interrumpió: " + error.localizedDescription
        }
        await refresh()
    }
}
