import SwiftUI
import UIKit
import WidgetKit

// Catalog entries mirror the registered WidgetKit kinds. Names are checked
// against all 18 actual declarations by the release preflight.
enum WidgetPreviewKind: String, CaseIterable, Identifiable {
    case classic = "GrimoireWidget"
    case classicClear = "GrimoireWidgetNative"
    case classicCrystal = "GrimoireWidgetCrystalSmall"
    case album = "GrimoireWidgetAlbum"
    case albumGlass = "GrimoireWidgetAlbumGlass"
    case albumGlassOval = "GrimoireWidgetAlbumGlassOval"
    case albumCrystal = "GrimoireWidgetAlbumCrystal"
    case albumCrystalOval = "GrimoireWidgetAlbumCrystalOval"
    case hello = "GrimoireWidgetSmallInfoColor"
    case helloPastel = "GrimoireWidgetSmallInfoPastel"
    case helloGlass = "GrimoireWidgetSmallInfoGlass"
    case helloCrystal = "GrimoireWidgetSmallInfoCrystal"
    case panorama = "GrimoireWidgetMedium"
    case panoramaClear = "GrimoireWidgetNativeMedium"
    case panoramaCrystal = "GrimoireWidgetCrystalMedium"
    case info = "GrimoireWidgetMedium04Clear"
    case infoGlass = "GrimoireWidgetMedium04Glass"
    case infoCrystal = "GrimoireWidgetMedium04Crystal"
    var id: String { rawValue }
    var name: String {
        switch self {
        case .classic: return "Clásico"
        case .classicClear: return "Clásico Transparente"
        case .classicCrystal: return "Clásico Crystal"
        case .album: return "Álbum"
        case .albumGlass: return "Álbum Glass"
        case .albumGlassOval: return "Álbum Glass Oval"
        case .albumCrystal: return "Álbum Crystal"
        case .albumCrystalOval: return "Álbum Crystal Oval"
        case .hello: return "Hello"
        case .helloPastel: return "Hello Pastel"
        case .helloGlass: return "Hello Glass"
        case .helloCrystal: return "Hello Crystal"
        case .panorama: return "Panorama"
        case .panoramaClear: return "Panorama Transparente"
        case .panoramaCrystal: return "Panorama Crystal"
        case .info: return "Info"
        case .infoGlass: return "Info Glass"
        case .infoCrystal: return "Info Crystal"
        }
    }
    var isMedium: Bool {
        switch self {
        case .panorama, .panoramaClear, .panoramaCrystal, .info, .infoGlass, .infoCrystal: return true
        default: return false
        }
    }
    var nativeMaterial: Bool {
        switch self {
        case .helloGlass, .albumGlass, .albumGlassOval, .infoGlass: return true
        default: return false
        }
    }
    var crystal: Bool {
        switch self {
        case .classicCrystal, .panoramaCrystal, .helloCrystal, .infoCrystal, .albumCrystal, .albumCrystalOval: return true
        default: return false
        }
    }
    var isTransparent: Bool {
        switch self {
        case .classicClear, .panoramaClear, .album, .info: return true
        default: return false
        }
    }
}

@MainActor enum WidgetPreviewSample {
    static let now = Date()
    static let weather = WeatherReading(current: 22, nextHour: 23, tomorrowHigh: 25,
                                       code: 2, isDay: true, fetchedAt: now)
    static let forecast = GlassForecast(current: weather, hours: (1...5).map {
        GlassHour(date: now.addingTimeInterval(Double($0)*3600), temperature: Double(22+$0), code: 1, day: true)
    })
    static let photo: UIImage? = {
        guard let url = Bundle.main.url(forResource: "header-grimoire", withExtension: "jpg") else { return nil }
        return UIImage(contentsOfFile: url.path)
    }()
}

@MainActor private struct WidgetCatalogPreview: View {
    let kind: WidgetPreviewKind
    var body: some View {
        GeometryReader { geometry in
            let radius = min(geometry.size.width, geometry.size.height)*0.19
            ZStack {
                // Illustrative neutral backdrop for transparent/native
                // materials; the actual system descriptor is owned by iOS.
                LinearGradient(colors: [Color(red: 0.25, green: 0.31, blue: 0.37),
                                        Color(red: 0.12, green: 0.16, blue: 0.21)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if kind.nativeMaterial {
                    RoundedRectangle(cornerRadius: radius)
                        .fill(.ultraThinMaterial)
                        .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(.white.opacity(0.17),lineWidth: 1) }
                }
                switch kind {
                case .hello, .helloPastel, .helloGlass, .helloCrystal:
                    HelloWidgetPreview.render(kind)
                case .info, .infoGlass, .infoCrystal:
                    InfoWidgetPreview.render(kind)
                default:
                    ClassicWidgetPreview.render(kind)
                }
            }
            .containerShape(RoundedRectangle(cornerRadius: radius))
            .clipShape(RoundedRectangle(cornerRadius: radius))
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .aspectRatio(kind.isMedium ? 1480.0/708.0 : 1, contentMode: .fit)
        .environment(\.colorScheme, .dark)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

@MainActor struct GrimoireWidgetsPage: View {
    @Environment(\.colorScheme) private var scheme
    private var background: Color { Color(white: scheme == .dark ? 0.07 : 0.96) }
    private var surface: Color { scheme == .dark ? Color(white: 0.14) : .white }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .center) {
                    Text("Widgets.").font(.system(size: 35, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    PlumpyIcon("widget.catalog", size: 36)
                }
                Text("Una pantalla, a tu manera.").font(.subheadline).foregroundStyle(.secondary)
                section("Small", count: WidgetPreviewKind.allCases.filter { !$0.isMedium }.count)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(WidgetPreviewKind.allCases.filter { !$0.isMedium }) { kind in card(kind) }
                }
                section("Medium", count: WidgetPreviewKind.allCases.filter(\.isMedium).count)
                LazyVStack(spacing: 12) {
                    ForEach(WidgetPreviewKind.allCases.filter(\.isMedium)) { kind in card(kind) }
                }
                Text("Vistas ilustrativas con datos de ejemplo. Los materiales de cristal se adaptan a iOS y al fondo de pantalla.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(20)
        }
        .background(background)
        .navigationBarTitleDisplayMode(.inline)
    }
    private func section(_ name: String, count: Int) -> some View {
        HStack {
            Text(name).font(.headline)
            Spacer()
            Text("\(count) diseños").font(.caption).foregroundStyle(.secondary)
        }
    }
    private func card(_ kind: WidgetPreviewKind) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            WidgetCatalogPreview(kind: kind)
            Text(kind.name).font(.system(size: 15, weight: .semibold))
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            if kind == .classic || kind == .classicClear || kind == .classicCrystal {
                Text("4 diseños editables").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12).background(surface, in: RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }
}
