import SwiftUI
import WidgetKit
import AppIntents
import UIKit
import CoreText

enum InfoFinish: String, AppEnum {
    case color, pastel, liquid, crystal, blur
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Acabado Hello"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .color: "Colorida original", .pastel: "Colorida nueva",
        .liquid: "Liquid Glass", .crystal: "Crystal", .blur: "Blur"
    ]
    var defaultOuter: Double {
        switch self { case .color: return 0.85; case .pastel: return 1; case .liquid: return 0.45; case .crystal: return 0.15; case .blur: return 0.35 }
    }
    var defaultInner: Double {
        switch self { case .color: return 0.95; case .pastel: return 1; case .liquid: return 0.55; case .crystal: return 0.25; case .blur: return 0.45 }
    }
}
struct SmallInfoConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Small · Hello"
    @Parameter(title: "Mostrar Hello", default: true) var showHello: Bool
    @Parameter(title: "Mostrar こんにちは", default: false) var japanese: Bool
    @Parameter(title: "Todos los iconos en colores Grimoire", default: false) var pastelWeather: Bool
    @Parameter(title: "Acabado (solo Unificada)", default: .color) var style: InfoFinish
    @Parameter(title: "Opacidad exterior (automática si vacía)") var outer: AlbumOpacity?
    @Parameter(title: "Opacidad interior (automática si vacía)") var inner: AlbumOpacity?
    @Parameter(title: "Acción Hello") var home: SystemShortcut?
    @Parameter(title: "Abrir Reloj") var clock: SystemShortcut?
    @Parameter(title: "Abrir Calendario") var calendar: SystemShortcut?
    @Parameter(title: "Abrir próximo evento") var event: SystemShortcut?
    @Parameter(title: "Abrir Clima") var weather: SystemShortcut?
    static var parameterSummary: some ParameterSummary {
        Summary {
            \.$showHello
            \.$japanese
            \.$pastelWeather
            \.$style
            \.$outer
            \.$inner
            \.$home
            \.$clock
            \.$calendar
            \.$event
            \.$weather
        }
    }
}
private struct SmallInfoEntry: TimelineEntry {
    let date: Date
    let reading: WeatherReading
    let event: HelloEventReading
    let configuration: SmallInfoConfiguration
}
private struct SmallInfoProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SmallInfoEntry {
        SmallInfoEntry(date: .now, reading: .empty, event: .preview, configuration: SmallInfoConfiguration())
    }
    func snapshot(for configuration: SmallInfoConfiguration, in context: Context) async -> SmallInfoEntry {
        let now = Date()
        let event = context.isPreview ? HelloEventReading.preview : await HelloCalendarSource.shared.read(at: now)
        return SmallInfoEntry(date: now, reading: ForecastDisk.cached(at: now)?.reading(at: now) ?? .empty,
                              event: event, configuration: configuration)
    }
    func timeline(for configuration: SmallInfoConfiguration, in context: Context) async -> Timeline<SmallInfoEntry> {
        if !context.isPreview && WidgetInteraction.current(at: .now) == nil {
            await WeatherService.shared.refreshIfDue(at: .now)
        }
        let now = Date()
        let cache = ForecastDisk.cached(at: now)
        if !context.isPreview {
            ShortcutReceipt.confirmTimeline(at: now, weatherSource: cache?.source,
                weatherFetchedAt: cache?.fetchedAt, activity: nil)
        }
        let event = context.isPreview ? HelloEventReading.preview : await HelloCalendarSource.shared.read(at: now)
        let refresh = HelloEventPolicy.refresh(at: now, event: event, weather: ForecastDisk.nextRefresh(at: now, cache: cache))
        return Timeline(entries: [SmallInfoEntry(date: now, reading: cache?.reading(at: now) ?? .empty,
                                  event: event, configuration: configuration)], policy: .after(refresh))
    }
}
private enum InfoTypography {
    static let fontAvailable: Bool = {
        guard let url = Bundle.main.url(forResource: "VolteRounded-Bold", withExtension: "ttf") else { return false }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        return UIFont(name: "VolteRounded-Bold", size: 12) != nil
    }()
    static func font(_ size: CGFloat) -> Font {
        fontAvailable ? .custom("VolteRounded-Bold", size: size) : .system(size: size, weight: .bold, design: .rounded)
    }
}
@MainActor
private struct SmallInfoView: View {
    let entry: SmallInfoEntry
    let finish: InfoFinish
    var unified = false
    private let locale = Locale(identifier: "es_AR")
    // New palette sampled from the supplied icon screenshot: outer border
    // RGB 45/44/50, central panel RGB 51/51/63. Preserve the old palette.
    private var outerColor: Color { finish == .pastel ? Color(red: 45/255, green: 44/255, blue: 50/255) : Color(red: 57/255, green: 64/255, blue: 80/255) }
    private var innerColor: Color { finish == .pastel ? Color(red: 51/255, green: 51/255, blue: 63/255) : Color(red: 70/255, green: 77/255, blue: 95/255) }
    private let japaneseColor = Color(red: 157/255, green: 204/255, blue: 173/255)
    private var config: SmallInfoConfiguration { entry.configuration }
    private var outer: Double { config.outer?.fraction ?? finish.defaultOuter }
    private var inner: Double { config.inner?.fraction ?? finish.defaultInner }
    private func date(_ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = locale; f.calendar = .autoupdatingCurrent; f.timeZone = .autoupdatingCurrent
        f.dateFormat = pattern
        return f.string(from: entry.date)
    }
    private var weatherText: String {
        guard entry.reading.current != nil else { return "Clima no disponible" }
        return "\(GlassCondition.description(entry.reading.code)), con \(WeatherReading.degrees(entry.reading.current))C"
    }
    @ViewBuilder private func image(_ name: String) -> some View {
        if let url = Bundle.main.url(forResource: name, withExtension: "png"),
           let img = UIImage(contentsOfFile: url.path) {
            Image(uiImage: img).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit()
        } else {
            // No imitation or wrong Plumpy asset; missing resources are caught by the release preflight.
            Color.clear
        }
    }
    @ViewBuilder private func tap<V: View>(_ shortcut: SystemShortcut?, label: String, @ViewBuilder content: () -> V) -> some View {
        Group {
            if let shortcut {
                Button(intent: RunSystemShortcutIntent(shortcut: shortcut)) {
                    content().contentShape(.interaction, Rectangle())
                }
            } else {
                Button(intent: StayOnGlassSmall()) {
                    content().contentShape(.interaction, Rectangle())
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityHint(shortcut == nil ? "Elegí la acción en Editar widget" : "Abrir aplicación configurada")
    }
    // Distinct raster identities prevent stale dynamic tint and preserve Plumpy alpha.
    private func row(_ asset: String?, _ value: String, _ s: CGFloat) -> some View {
        HStack(spacing: 8*s) {
            Group {
                if let asset { image((config.pastelWeather ? "HelloGrimoire-" : "HelloWhite-") + asset) }
                else { Color.clear }
            }
            .frame(width: 16*s, height: 16*s)
            .accessibilityHidden(true)
            Text(value)
                .font(InfoTypography.font(11.5*s))
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 190*s, height: 34*s, alignment: .leading)
    }
    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height)/240
            let side = 240*s
            ZStack(alignment: .topLeading) {
                if finish == .crystal {
                    WidgetSurfaceLayer(surface: .crystal, alpha: outer)
                } else if finish == .blur {
                    WidgetSurfaceLayer(surface: .blur)
                } else if unified && finish == .liquid {
                    Color.clear.glassEffect(.clear, in: ContainerRelativeShape())
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                ContainerRelativeShape().fill(outerColor.opacity(outer))
                // The approved mockup uses a fixed inner panel, independent of content.
                RoundedRectangle(cornerRadius: 30*s, style: .continuous)
                    .fill(innerColor.opacity(inner))
                    .frame(width: 224*s, height: 193*s)
                    .position(x: 120*s, y: 135.5*s)
                    .allowsHitTesting(false)
                tap(config.home, label: "Saludo") {
                    HStack(spacing: 4*s) {
                        if config.showHello {
                            image("Medium04-Info").frame(width: 49*s, height: 16*s)
                        }
                        if config.japanese {
                            Text(config.showHello ? "- こんにちは" : "こんにちは")
                                .font(.system(size: 12*s, weight: .bold, design: .rounded))
                                .foregroundStyle(japaneseColor).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(width: 190*s, height: 24*s, alignment: .leading)
                }
                .position(x: 130*s, y: 21*s)
                .opacity(config.showHello || config.japanese ? 1 : 0)
                .allowsHitTesting(config.showHello || config.japanese)
                .accessibilityHidden(!config.showHello && !config.japanese)
                tap(config.clock, label: "Abrir Reloj") {
                    Text(.currentDate, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(locale))
                        .font(InfoTypography.font(23*s))
                        .monospacedDigit().lineLimit(1)
                        .frame(width: 190*s, height: 32*s, alignment: .leading)
                }
                .position(x: 130*s, y: 72*s)
                tap(config.calendar, label: "Abrir Calendario") {
                    row("SmallInfoCalendar", "Hoy es " + date("EEEE d") + "\n" + date("'de' MMMM"), s)
                }
                .position(x: 120*s, y: 116*s)
                // A previously configured battery action must not open the wrong app.
                tap(config.event ?? config.calendar, label: "Abrir próximo evento") {
                    row(entry.event.asset, entry.event.text(at: entry.date), s)
                        .privacySensitive()
                }
                .position(x: 120*s, y: 159*s)
                tap(config.weather, label: "Abrir Clima") {
                    let glyph = AlbumWeatherGlyph.asset(condition: entry.reading.appleCondition,
                                                       code: entry.reading.code, day: entry.reading.isDay)
                    row(glyph.map { "AlbumWeather-" + $0 }, weatherText, s)
                }
                .position(x: 120*s, y: 202*s)
            }
            .frame(width: side, height: side)
            .foregroundStyle(.white)
            .clipShape(ContainerRelativeShape())
            .frame(width: g.size.width, height: g.size.height)
        }
        .containerBackground(for: .widget) { Color.clear }
    }
}
private struct SmallInfoColorWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetSmallInfoColor", intent: SmallInfoConfiguration.self, provider: SmallInfoProvider()) { entry in
            SmallInfoView(entry: entry, finish: .color)
        }
        .configurationDisplayName("Hello · Colorida original")
        .description("Hora, fecha, próximo evento y clima; saludo configurable.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}

private struct SmallInfoGlassWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetSmallInfoGlass", intent: SmallInfoConfiguration.self, provider: SmallInfoProvider()) { entry in
            SmallInfoView(entry: entry, finish: .liquid)
        }
        .configurationDisplayName("Hello · Liquid Glass")
        .description("Hora, fecha, próximo evento y clima; saludo configurable.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}

private struct SmallInfoCrystalWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetSmallInfoCrystal", intent: SmallInfoConfiguration.self, provider: SmallInfoProvider()) { entry in
            SmallInfoView(entry: entry, finish: .crystal)
        }
        .configurationDisplayName("Hello · Crystal")
        .description("Hora, fecha, próximo evento y clima; saludo configurable.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}

private struct SmallInfoPastelWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetSmallInfoPastel", intent: SmallInfoConfiguration.self, provider: SmallInfoProvider()) { entry in
            SmallInfoView(entry: entry, finish: .pastel)
        }
        .configurationDisplayName("Hello · Colorida nueva")
        .description("Nueva paleta basada en la referencia de iconos.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}
private struct SmallInfoUnifiedWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetSmallInfoUnified", intent: SmallInfoConfiguration.self, provider: SmallInfoProvider()) { entry in
            SmallInfoView(entry: entry, finish: entry.configuration.style, unified: true)
        }
        .configurationDisplayName("Hello · Unificada (experimental)")
        .description("Elegí Colorida original, nueva, Liquid Glass, Crystal o Blur desde Editar widget. El cristal depende de iOS.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}
struct SmallInfoBundle: WidgetBundle {
    var body: some Widget {
        SmallInfoColorWidget()
        SmallInfoGlassWidget()
        SmallInfoCrystalWidget()
        SmallInfoPastelWidget()
        SmallInfoUnifiedWidget()
    }
}
