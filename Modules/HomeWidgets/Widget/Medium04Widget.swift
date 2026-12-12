import SwiftUI
import Foundation
import WidgetKit
import AppIntents
import UIKit

// Original Widgy export: Lokki, Medium Widget 1.
// The export uses independent 0...1600 horizontal/vertical design coordinates.
// PNGs are the original unmodified resources; no screenshot of the wallpaper.
#if GRIMOIRE_HOST
// Preview-only values: not registered as App Intents.
struct Medium04Configuration {
    var home: SystemShortcut? = nil
    var clock: SystemShortcut? = nil
    var calendar: SystemShortcut? = nil
    var weather: SystemShortcut? = nil
    var backgroundOpacity: AlbumOpacity = .full
    var imageOpacity: AlbumOpacity = .full
    var buttonOpacity: AlbumOpacity = .full
}
#else
struct Medium04Configuration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Info"
    @Parameter(title: "Acción del saludo") var home: SystemShortcut?
    @Parameter(title: "Abrir Reloj") var clock: SystemShortcut?
    @Parameter(title: "Abrir Calendario") var calendar: SystemShortcut?
    @Parameter(title: "Abrir Clima") var weather: SystemShortcut?
    @Parameter(title: "Opacidad del fondo", default: .full) var backgroundOpacity: AlbumOpacity
    @Parameter(title: "Opacidad de imágenes", default: .full) var imageOpacity: AlbumOpacity
    @Parameter(title: "Opacidad de botones", default: .full) var buttonOpacity: AlbumOpacity
    static var parameterSummary: some ParameterSummary {
        Summary {
            \.$home
            \.$clock
            \.$calendar
            \.$weather
            \.$backgroundOpacity
            \.$imageOpacity
            \.$buttonOpacity
        }
    }
    init() {}
}
#endif

private struct Medium04Entry: TimelineEntry {
    let date: Date
    let reading: WeatherReading
    let configuration: Medium04Configuration
}

#if !GRIMOIRE_HOST
private struct Medium04Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Medium04Entry {
        Medium04Entry(date: .now, reading: .empty, configuration: Medium04Configuration())
    }
    func snapshot(for configuration: Medium04Configuration, in context: Context) async -> Medium04Entry {
        let now = Date()
        return Medium04Entry(date: now, reading: ForecastDisk.cached(at: now)?.reading(at: now) ?? .empty, configuration: configuration)
    }
    func timeline(for configuration: Medium04Configuration, in context: Context) async -> Timeline<Medium04Entry> {
        if !context.isPreview && WidgetInteraction.current(at: .now) == nil {
            await WeatherService.shared.refreshIfDue(at: .now)
        }
        let now = Date()
        let cache = ForecastDisk.cached(at: now)
        if !context.isPreview {
            ShortcutReceipt.confirmTimeline(at: now, weatherSource: cache?.source,
                weatherFetchedAt: cache?.fetchedAt, activity: nil)
        }
        let next = ForecastDisk.nextRefresh(at: now, cache: cache)
        let midnight = Calendar.autoupdatingCurrent.dateInterval(of: .day, for: now)?.end ?? now.addingTimeInterval(3600)
        let nextHour = Date(timeIntervalSince1970: (floor(now.timeIntervalSince1970 / 3600) + 1) * 3600)
        GWInstallGlassDescriptorHook()
        // Widgy animates both the indicator X position and fill width against
        // minute-of-day (keyframes at 00:00 and 23:59).
        // Supply dated entries so the clock and indicator move together.
        let deadline = min(next, min(midnight, nextHour))
        var dates = [now]
        var minute = Date(timeIntervalSince1970: (floor(now.timeIntervalSince1970 / 60) + 1) * 60)
        while minute < deadline && dates.count < 61 {
            dates.append(minute)
            minute = minute.addingTimeInterval(60)
        }
        return Timeline(entries: dates.map { date in
            Medium04Entry(date: date, reading: cache?.reading(at: date) ?? .empty,
                          configuration: configuration)
        }, policy: .after(deadline))
    }
}

#endif

private enum Medium04Material {
    case clear, glass, crystal
}

private struct Medium04Raster: View {
    let name: String
    let fraction: Double
    var body: some View {
        if let url = WidgetArtwork.bundle.url(forResource: "Medium04-" + name, withExtension: "png"),
           let image = UIImage(contentsOfFile: url.path) {
            let output = alpha(image)
            Image(uiImage: output)
                .resizable()
                .widgetAccentedRenderingMode(.fullColor)
                .scaledToFit()
                .accessibilityHidden(true)
        } else {
            Color.clear.accessibilityHidden(true)
        }
    }
    private func alpha(_ image: UIImage) -> UIImage {
        let value = min(1, max(0, fraction))
        if value == 1 { return image }
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = image.scale
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size), blendMode: .normal, alpha: CGFloat(value))
        }
    }
}

private struct Medium04View: View {
    let entry: Medium04Entry
    let material: Medium04Material
    private let locale = Locale(identifier: "es_AR")

    // Independent AppIntent buttons. No default URL to the host app.
    // Neutral regions use the same extension-only intent as unconfigured controls.
    @ViewBuilder private func action<V: View>(_ shortcut: SystemShortcut?, label: String, @ViewBuilder content: () -> V) -> some View {
        if let shortcut {
            #if GRIMOIRE_HOST
            content().contentShape(.interaction, Rectangle())
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            #else
            Button(intent: RunSystemShortcutIntent(shortcut: shortcut)) {
                content().contentShape(.interaction, Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            #endif
        } else {
            #if GRIMOIRE_HOST
            content().contentShape(.interaction, Rectangle())
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            #else
            Button(intent: StayOnGlassSmall()) {
                content().contentShape(.interaction, Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            #endif
        }
    }

    private var weatherLabel: String {
        guard entry.reading.current != nil else { return "—" }
        return WeatherReading.degrees(entry.reading.current) + " " + GlassCondition.description(entry.reading.code)
    }

    // All rectangle coordinates are extracted from the original export's
    // b (left), c (top), d (width), e (height), with a 1600x1600 normalized
    // coordinate space, not a square physical aspect ratio.
    private func dateString(_ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = Calendar.autoupdatingCurrent
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = pattern
        return formatter.string(from: entry.date)
    }

    var body: some View {
        GeometryReader { g in
            let x = g.size.width / Medium04Geometry.canvas
            let y = g.size.height / Medium04Geometry.canvas
            let c = entry.configuration
            let calendar = Calendar.autoupdatingCurrent
            let minute = calendar.component(.hour, from: entry.date) * 60
                       + calendar.component(.minute, from: entry.date)
            // Fill's right edge coincides with center of indicator.
            let indicatorCenter = Medium04Geometry.indicatorCenter(minute: minute)
            let fillWidth = Medium04Geometry.fillWidth(minute: minute)
            let artwork = Medium04Geometry.artwork
            let regions = Medium04Geometry.tapRegions(minute: minute)
            ZStack(alignment: .topLeading) {
                // Source artwork (layer 31), width 1600, height 1300, y 140.
                // Preserve the PNG's native aspect ratio and source layer alpha.
                Medium04Raster(name: "Artwork", fraction: 0.20 * c.imageOpacity.fraction)
                    .frame(width: artwork.width*x, height: artwork.height*y)
                    .position(x: artwork.midX*x, y: artwork.midY*y)
                    .allowsHitTesting(false)

                // Fill (layer 33): original keyframes 150...1450.
                // White 100% -> white 15%, layer opacity 25%.
                LinearGradient(colors: [Color.white.opacity(0.25 * c.backgroundOpacity.fraction),
                                        Color.white.opacity(0.0375 * c.backgroundOpacity.fraction)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(width: fillWidth*x, height: 1600*y)
                    .position(x: fillWidth*x/2, y: 800*y)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                // PNG rail and both text boxes share the SAME absolute X.
                // Original layers 27/30/29. No nested coordinates and no
                // variable-width live text left-aligning within the capsule.
                Medium04Raster(name: "Indicator", fraction: c.buttonOpacity.fraction)
                    .frame(width: Medium04Geometry.indicatorWidth*x, height: Medium04Geometry.canvas*y)
                    .position(x: indicatorCenter*x, y: 800*y)
                    .allowsHitTesting(false)
                // Tile the entire root with non-overlapping interactive regions.
                // Only the visible capsule opens Clock; its rail is decorative.
                ForEach(regions.indices, id: \.self) { index in
                    let region = regions[index]
                    let box = region.box
                    action(shortcut(for: region.role), label: label(for: region.role)) {
                        ZStack(alignment: .topLeading) {
                            Color.clear
                            regionContent(region, x: x, y: y)
                        }
                        .frame(width: box.width*x, height: box.height*y)
                    }
                    .frame(width: box.width*x, height: box.height*y)
                    .position(x: box.midX*x, y: box.midY*y)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .foregroundStyle(.white)
        .containerBackground(for: .widget) { Color.clear }
        .background {
            if material == .crystal {
                WidgetSurfaceLayer(surface: .crystal, wide: true, alpha: entry.configuration.backgroundOpacity.fraction)
            }
        }
    }


    private func shortcut(for role: Medium04Geometry.TapRole) -> SystemShortcut? {
        switch role {
        case .greeting: return entry.configuration.home
        case .day, .month: return entry.configuration.calendar
        case .weather: return entry.configuration.weather
        case .clock: return entry.configuration.clock
        case .neutral: return nil
        }
    }

    private func label(for role: Medium04Geometry.TapRole) -> String {
        switch role {
        case .greeting: return "Acción del saludo"
        case .day: return "Abrir Calendario"
        case .month: return "Abrir Calendario, mes actual"
        case .weather: return "Abrir Clima"
        case .clock: return "Abrir Reloj"
        case .neutral: return "Sin acción"
        }
    }

    @ViewBuilder private func regionContent(_ region: Medium04Geometry.TapRegion, x: CGFloat, y: CGFloat) -> some View {
        let box = region.box
        let c = entry.configuration
        switch region.role {
        case .greeting:
            let target = Medium04Geometry.hello
            Medium04Raster(name: "Info", fraction: c.imageOpacity.fraction)
                .frame(width: target.width*x, height: target.height*y)
                .position(x: (target.midX-box.minX)*x, y: (target.midY-box.minY)*y)
        case .day:
            let target = Medium04Geometry.day
            infoText(dateString("dd EEEE"), x: x, y: y, alignment: .trailing)
                .position(x: (target.midX-box.minX)*x, y: (target.midY-box.minY)*y)
        case .month:
            let target = Medium04Geometry.month
            infoText(dateString("MMMM"), x: x, y: y, alignment: .trailing)
                .position(x: (target.midX-box.minX)*x, y: (target.midY-box.minY)*y)
        case .weather:
            let target = Medium04Geometry.weather
            infoText(weatherLabel, x: x, y: y, alignment: .leading)
                .position(x: (target.midX-box.minX)*x, y: (target.midY-box.minY)*y)
        case .clock:
            clockText(dateString("HH"), x: x, y: y)
                .position(x: box.width*x/2, y: (Medium04Geometry.hourY + Medium04Geometry.digitHeight/2-box.minY)*y)
            clockText(dateString("mm"), x: x, y: y)
                .position(x: box.width*x/2, y: (Medium04Geometry.minuteY + Medium04Geometry.digitHeight/2-box.minY)*y)
        case .neutral:
            Color.clear
        }
    }

    private func clockText(_ text: String, x: CGFloat, y: CGFloat) -> some View {
        Text(text)
            .font(.system(size: 160*y*0.78, weight: .medium, design: .monospaced))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .multilineTextAlignment(.center)
            .frame(width: Medium04Geometry.indicatorWidth*x, height: Medium04Geometry.digitHeight*y, alignment: .center)
    }

    private func infoText(_ text: String, x: CGFloat, y: CGFloat, alignment: Alignment) -> some View {
        Text(text)
            // Source font enum 22 is not yet decoded; keep the existing
            // rounded-medium fallback, but use the exact source text box.
            .font(.system(size: 132*y*0.80, weight: .medium, design: .rounded))
            .foregroundStyle(.white.opacity(0.60))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
            .frame(width: 550*x, height: 132*y, alignment: alignment)
    }

}

#if !GRIMOIRE_HOST
struct Medium04GrimoireWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetMedium04Clear", intent: Medium04Configuration.self, provider: Medium04Provider()) { entry in
            Medium04View(entry: entry, material: .clear)
        }
        .configurationDisplayName("Info")
        .description("Fecha, saludo, clima y reloj, con transparencia nativa.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}

struct Medium04GlassWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetMedium04Glass", intent: Medium04Configuration.self, provider: Medium04Provider()) { entry in
            Medium04View(entry: entry, material: .glass)
        }
        .configurationDisplayName("Info Glass")
        .description("Mismo diseño con material óptico nativo de iOS.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}

struct Medium04CrystalWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetMedium04Crystal", intent: Medium04Configuration.self, provider: Medium04Provider()) { entry in
            Medium04View(entry: entry, material: .crystal)
        }
        .configurationDisplayName("Info Crystal")
        .description("Fecha, saludo, clima y reloj con superficie perlada translúcida.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}

#endif

#if GRIMOIRE_HOST
@MainActor enum InfoWidgetPreview {
    static func render(_ kind: WidgetPreviewKind) -> some View {
        Medium04View(entry: Medium04Entry(date: WidgetPreviewSample.now,
            reading: WidgetPreviewSample.weather, configuration: Medium04Configuration()),
            material: kind == .infoCrystal ? .crystal : (kind == .infoGlass ? .glass : .clear))
    }
}
#endif
