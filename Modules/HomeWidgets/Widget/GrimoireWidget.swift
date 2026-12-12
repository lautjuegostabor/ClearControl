import SwiftUI
import Foundation
import WidgetKit
import AppIntents
import UIKit

enum Page: String, AppEnum {
    case calendar, home, weather
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Pantalla"
    static var caseDisplayRepresentations: [Page: DisplayRepresentation] = [
        .calendar: "Calendario", .home: "Inicio", .weather: "Clima"
    ]
    var indicator: Color {
        switch self {
        case .calendar: return Color(red: 0.32, green: 0.95, blue: 0.10)
        case .home: return Color(white: 0.56)
        case .weather: return Color(red: 1, green: 0.28, blue: 0.13)
        }
    }
    var label: String {
        switch self {
        case .calendar: return "Calendario"
        case .home: return "Inicio"
        case .weather: return "Clima"
        }
    }
}

// Preserve the original medium kind and navigation state for installed widgets.
private enum Store {
    private static let key = "grimoire.widgets.navigation.state.v2"
    private static let lock = NSLock()
    static var page: Page {
        let raw = UserDefaults.standard.string(forKey: key)?.split(separator: "|").first.map(String.init)
        return raw.flatMap(Page.init(rawValue:)) ??
            Page(rawValue: UserDefaults.standard.string(forKey: "grimoire.widgets.activePage.v1") ?? "") ?? .home
    }
    static func select(_ page: Page) {
        lock.lock(); defer { lock.unlock() }
        // A single write carries both the selected page and the reload reason.
        WidgetInteraction.mark()
        UserDefaults.standard.set(page.rawValue + "|tap", forKey: key)
    }
    static func consumeTap() -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let raw = UserDefaults.standard.string(forKey: key), raw.hasSuffix("|tap") else { return false }
        UserDefaults.standard.set(String(raw.dropLast(4)), forKey: key)
        return true
    }
}

#if !GRIMOIRE_HOST
struct SelectPage: AppIntent {
    static var title: LocalizedStringResource = "Cambiar pantalla"
    static var openAppWhenRun = false
    static var allowedExecutionTargets: IntentExecutionTargets { .widgetKitExtension }
    @Parameter(title: "Pantalla") var page: Page
    init() {}
    init(_ page: Page) { self.page = page }
    func perform() async throws -> some IntentResult {
        Store.select(page)
        return .result()
    }
}
#endif

// Consume taps on the informational home panel without launching the host.
#if !GRIMOIRE_HOST
struct StayOnWidget: AppIntent {
    static var title: LocalizedStringResource = "Permanecer en Grimoire"
    static var openAppWhenRun = false
    static var allowedExecutionTargets: IntentExecutionTargets { .widgetKitExtension }
    func perform() async throws -> some IntentResult {
        Store.select(Store.page) // cache-only reload; no page change
        return .result()
    }
}
#endif

enum SmallDesign: String, AppEnum {
    case glass, clear, animated, album
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Diseño"
    static var caseDisplayRepresentations: [SmallDesign: DisplayRepresentation] = [
        .glass: "Pronóstico", .clear: "Fecha y clima", .animated: "Actividad", .album: "Álbum"
    ]
}

#if GRIMOIRE_HOST
// Preview-only values: not registered as App Intents.
struct ClearConfiguration {
    var home: SystemShortcut? = nil
    var mediumBackgroundOpacity: AlbumOpacity = .full
    var mediumImageOpacity: AlbumOpacity = .full
    var mediumButtonOpacity: AlbumOpacity = .full
    var weather: SystemShortcut? = nil
    var calendar: SystemShortcut? = nil
    var design: SmallDesign = .glass
    var album: AlbumEntity? = nil
    var albumAction: SystemShortcut? = nil
    var albumClockAction: SystemShortcut? = nil
    var albumWeatherAction: SystemShortcut? = nil
    var albumRotation: AlbumRotation = .halfHour
    var albumOpacity: AlbumOpacity = .ninetyFive
    var albumOuterOpacity: AlbumOpacity = .ninety
    var albumInnerOpacity: AlbumOpacity = .full
    var albumOrder: AlbumOrder = .shuffled
    var activityAction: SystemShortcut? = nil
    var activityProvider: ActivityProvider = .miFitness
    var customActivitySource: String? = nil
}
#else
struct ClearConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Acciones de Grimoire"
    static var description: IntentDescription = "Elegí las aplicaciones que abrirá cada pantalla."
    @Parameter(title: "Acción principal") var home: SystemShortcut?
    @Parameter(title: "Opacidad del fondo", default: .full) var mediumBackgroundOpacity: AlbumOpacity
    @Parameter(title: "Opacidad de imágenes", default: .full) var mediumImageOpacity: AlbumOpacity
    @Parameter(title: "Opacidad de botones", default: .full) var mediumButtonOpacity: AlbumOpacity
    @Parameter(title: "Abrir Clima") var weather: SystemShortcut?
    @Parameter(title: "Abrir Calendario") var calendar: SystemShortcut?
    @Parameter(title: "Diseño", default: .glass) var design: SmallDesign
    @Parameter(title: "Álbum de Fotos") var album: AlbumEntity?
    @Parameter(title: "Abrir Fotos") var albumAction: SystemShortcut?
    @Parameter(title: "Abrir Reloj") var albumClockAction: SystemShortcut?
    @Parameter(title: "Abrir Clima") var albumWeatherAction: SystemShortcut?
    @Parameter(title: "Rotación de fotos", default: .halfHour) var albumRotation: AlbumRotation
    @Parameter(title: "Opacidad de foto", default: .ninetyFive) var albumOpacity: AlbumOpacity
    @Parameter(title: "Opacidad del borde exterior", default: .ninety) var albumOuterOpacity: AlbumOpacity
    @Parameter(title: "Opacidad del borde interior", default: .full) var albumInnerOpacity: AlbumOpacity
    @Parameter(title: "Orden de fotos", default: .shuffled) var albumOrder: AlbumOrder
    @Parameter(title: "Abrir Actividad") var activityAction: SystemShortcut?
    @Parameter(title: "Fuente de actividad", default: .miFitness) var activityProvider: ActivityProvider
    @Parameter(title: "Otra fuente (nombre exacto)") var customActivitySource: String?
    static var parameterSummary: some ParameterSummary {
        When(widgetFamily: .equalTo, .systemSmall) {
            When(\.$design, .equalTo, .animated) {
                Summary {
                    \.$design
                    \.$calendar
                    \.$weather
                    \.$activityAction
                    \.$activityProvider
                    \.$customActivitySource
                }
            } otherwise: {
                When(\.$design, .equalTo, .album) {
                    Summary {
                        \.$design
                        \.$album
                        \.$albumRotation
                        \.$albumOpacity
                        \.$albumOuterOpacity
                        \.$albumInnerOpacity
                        \.$albumOrder
                        \.$albumAction
                        \.$albumClockAction
                        \.$albumWeatherAction
                    }
                } otherwise: {
                    Summary {
                        \.$design
                        \.$home
                    }
                }
            }
        } otherwise: {
            Summary {
                \.$home
                \.$weather
                \.$calendar
                \.$mediumBackgroundOpacity
                \.$mediumImageOpacity
                \.$mediumButtonOpacity
            }
        }
    }
    init() {}
}
#endif

private struct Entry: TimelineEntry {
    let date: Date
    let page: Page
    let weather: WeatherReading
    let glass: GlassForecast
    let configuration: ClearConfiguration
    var smallPage: Small21Page = .calendar
    var battery: Int? = nil
    var activity: ActivityReading? = nil
    var todayLow: Double? = nil
    var weatherSource: String? = nil
    var displayedWeatherFetchedAt: Date? = nil
    var appearanceRecord: AppearanceRecord? = nil
    var albumPhoto: UIImage? = nil
    var forceNativeClear = false
    var appearance: WidgetAppearance { forceNativeClear ? .clear : (appearanceRecord?.selection ?? .system) }
}

#if !GRIMOIRE_HOST
private struct Provider: AppIntentTimelineProvider {
    private func entry(at now: Date, configuration: ClearConfiguration, family: WidgetFamily, cache: ForecastCache?, battery: Int? = nil) -> Entry {
        let page = Store.page
        let smallPage = Small21Navigation.page
        let small = family == .systemSmall
        let animated = small && configuration.design == .animated
        let needsMediumWeather = !small && page == .weather
        let needsCurrent = small && (configuration.design == .clear || configuration.design == .album || (animated && smallPage == .weather))
        let glass: GlassForecast
        if small && configuration.design == .glass {
            glass = cache?.glassForecast(at: now) ?? .empty
        } else if needsCurrent {
            glass = GlassForecast(current: cache?.reading(at: now) ?? .empty, hours: [])
        } else { glass = .empty }
        let mediumWeather = needsMediumWeather ? cache?.reading(at: now) ?? .empty : .empty
        let displayedWeatherFetchedAt = mediumWeather.current != nil ? mediumWeather.fetchedAt :
            (glass.current.current != nil || !glass.hours.isEmpty ? cache?.fetchedAt : nil)
        return Entry(date: now, page: page,
            weather: mediumWeather,
            glass: glass,
            configuration: configuration,
            smallPage: smallPage,
            battery: battery,
            activity: animated && smallPage == .activity ? ActivityDisk.read(source: configuration.activityProvider.key(custom: configuration.customActivitySource), at: now) : nil,
            todayLow: animated && smallPage == .weather ? cache?.todayMinimum(at: now) : nil,
            weatherSource: cache?.source,
            displayedWeatherFetchedAt: displayedWeatherFetchedAt,
            appearanceRecord: WidgetAppearancePreference.currentRecord())
    }
    func placeholder(in context: Context) -> Entry {
        Entry(date: Date(), page: .home, weather: .empty, glass: .empty, configuration: ClearConfiguration())
    }
    func snapshot(for configuration: ClearConfiguration, in context: Context) async -> Entry {
        let battery = context.family == .systemSmall && configuration.design == .animated && !context.isPreview ? await BatteryReader.level() : nil
        let now = Date()
        var result = entry(at: now, configuration: configuration, family: context.family, cache: ForecastDisk.cached(at: now), battery: battery)
        if context.family == .systemSmall && configuration.design == .album && !context.isPreview {
            result.albumPhoto = AlbumPhotoAlpha.apply(await AlbumPhotoSource.image(album: configuration.album, date: now, rotation: configuration.albumRotation, order: configuration.albumOrder), opacity: configuration.albumOpacity.fraction)
        }
        return result
    }
    func timeline(for configuration: ClearConfiguration, in context: Context) async -> Timeline<Entry> {
        let started = ProcessInfo.processInfo.systemUptime
        let now = Date()
        let mark = context.isPreview ? nil : WidgetInteraction.current(at: now)
        let tap = mark != nil
        let appearancePending = !context.isPreview && WidgetAppearancePreference.needsTimeline(WidgetAppearancePreference.currentRecord())
        // An appearance-only refresh must not wait for meteorology or battery I/O.
        if !context.isPreview && !tap && !appearancePending {
            await WeatherService.shared.refreshIfDue(at: now)
        }
        // Read the latest state after any scheduled network request, never restore an old page.
        let date = Date()
        let midnight = Calendar.autoupdatingCurrent.dateInterval(of: .day, for: date)?.end ?? date.addingTimeInterval(3600)
        let cache = ForecastDisk.cached(at: date)
        let planned = ForecastDisk.nextRefresh(at: date, cache: cache)
        let refresh = planned // navigation redraws cached data; do not add a 60-second refresh
        let nextHour = Date(timeIntervalSince1970: (floor(date.timeIntervalSince1970 / 3600) + 1) * 3600)
        let next = context.family == .systemSmall ? min(refresh, nextHour) : min(midnight, refresh)
        var battery: Int?
        if context.family == .systemSmall && configuration.design == .animated && !context.isPreview {
            if tap || appearancePending { battery = BatteryReader.cached(at: date) }
            else { battery = await BatteryReader.level() }
        }
        var currentEntry = entry(at: date, configuration: configuration, family: context.family, cache: cache, battery: battery)
        var entries: [Entry] = []
        var deadline = next
        if context.family == .systemSmall && configuration.design == .album && !context.isPreview {
            currentEntry.albumPhoto = AlbumPhotoAlpha.apply(await AlbumPhotoSource.image(album: configuration.album, date: date, rotation: configuration.albumRotation, order: configuration.albumOrder), opacity: configuration.albumOpacity.fraction)
            entries.append(currentEntry)
            var boundary = AlbumSchedule.nextDate(date, seconds: configuration.albumRotation.seconds)
            // A short precomputed timeline rotates even when the host app is closed.
            // Keep at most two additional small images per timeline.
            var previous = currentEntry.albumPhoto
            if configuration.album != nil && AlbumLibrary.authorized {
                for _ in 0..<2 {
                    if boundary >= next { break }
                    var future = entry(at: boundary, configuration: configuration, family: context.family, cache: cache)
                    let loaded = AlbumPhotoAlpha.apply(await AlbumPhotoSource.image(album: configuration.album, date: boundary, rotation: configuration.albumRotation, order: configuration.albumOrder), opacity: configuration.albumOpacity.fraction)
                    future.albumPhoto = loaded ?? previous
                    previous = future.albumPhoto
                    entries.append(future)
                    boundary = boundary.addingTimeInterval(configuration.albumRotation.seconds)
                }
            }
            deadline = min(next, boundary)
        } else {
            entries = [currentEntry]
        }
        if !context.isPreview {
            GWInstallGlassDescriptorHook()
            WidgetAppearancePreference.acknowledgeTimeline(currentEntry.appearanceRecord)
            if GWGlassDescriptorHookAvailable() == 0, let record = WidgetAppearancePreference.currentRecord(), record.mode != 0 {
                WidgetAppearancePreference.report(mode:Int32(record.mode),revision:record.revision,outcome:3)
            }
            ShortcutReceipt.confirmTimeline(at: date, weatherSource: currentEntry.weatherSource,
                                            weatherFetchedAt: currentEntry.displayedWeatherFetchedAt, activity: currentEntry.activity)
        }
        let timeline = Timeline(entries: entries, policy: .after(deadline))
        if let mark { WidgetInteraction.finish(mark, started: started, ended: ProcessInfo.processInfo.systemUptime) }
        return timeline
    }
}

#endif

private let spanish = Locale(identifier: "es_AR")

// Artwork dimensions and positions are based on the original 1480 × 708 PNGs.
// Preserve the asset's native proportions and existing alpha; apply the
// selected multiplier to its pixels before WidgetKit archives the image.
struct OriginalImage: View {
    let name: String
    var alpha: Double = 1
    private var rendered: Image {
        guard alpha < 1, let image = UIImage(named: name, in: WidgetArtwork.bundle, compatibleWith: nil) else { return Image(name, bundle: WidgetArtwork.bundle) }
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = image.scale
        format.preferredRange = .standard
        let result = UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size), blendMode: .normal,
                       alpha: CGFloat(max(0, alpha)))
        }
        return Image(uiImage: result)
    }
    var body: some View {
        rendered.resizable().widgetAccentedRenderingMode(.fullColor)
            .accessibilityHidden(true)
    }
}

private struct ClearView: View {
    let entry: Entry
    var crystal = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        GeometryReader { geometry in
            let s = min(geometry.size.width / 1480, geometry.size.height / 708)
            ZStack {
                if crystal {
                    // Cover the host bounds without drawing an outer corner or border.
                    CrystalSurface(alpha: entry.configuration.mediumBackgroundOpacity.fraction)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                ZStack(alignment: .topLeading) {
                    if !crystal {
                        // Preserve the original artwork in every non-Crystal instance.
                        OriginalImage(name: "OriginalFrame", alpha: entry.configuration.mediumBackgroundOpacity.fraction)
                            .frame(width: 1480 * s, height: 708 * s)
                            .transition(.identity)
                    }
                ZStack {
                    panel(s: s)
                        .id(entry.page)
                        .transition(.blurReplace)
                }
                .frame(width: 1164 * s, height: 652 * s)
                .clipped()
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: entry.page)
                .position(x: 610 * s, y: 354 * s)
                NavigationRail(active: entry.page, s: s, alpha: entry.configuration.mediumButtonOpacity.fraction)
                    .frame(width: 173 * s, height: 506 * s)
                    .position(x: 1334.5 * s, y: 352 * s)
                    .transition(.identity)
            }
                .frame(width: 1480 * s, height: 708 * s)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .foregroundStyle(.white)
        .containerBackground(for: .widget) { entry.appearance == .system ? Color.black.opacity(0.12 * entry.configuration.mediumBackgroundOpacity.fraction) : Color.clear }
    }

    @ViewBuilder private func panel(s: CGFloat) -> some View {
        let unit = s * 1164 / 824
        switch entry.page {
        case .home:
            if let shortcut = entry.configuration.home {
                #if GRIMOIRE_HOST
                HomePage(date: entry.date, s: s, imageAlpha: entry.configuration.mediumImageOpacity.fraction)
                        .contentShape(.interaction, RoundedRectangle(cornerRadius: 100 * s))
                .buttonStyle(.plain)
                .accessibilityLabel("Inicio, fecha actual")
                #else
                Button(intent: RunSystemShortcutIntent(shortcut: shortcut)) {
                    HomePage(date: entry.date, s: s, imageAlpha: entry.configuration.mediumImageOpacity.fraction)
                        .contentShape(.interaction, RoundedRectangle(cornerRadius: 100 * s))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Inicio, fecha actual")
                #endif
            } else {
                #if GRIMOIRE_HOST
                HomePage(date: entry.date, s: s, imageAlpha: entry.configuration.mediumImageOpacity.fraction)
                        .contentShape(.interaction, RoundedRectangle(cornerRadius: 100 * s))
                .buttonStyle(.plain)
                .accessibilityLabel("Inicio, fecha actual")
                #else
                Button(intent: StayOnWidget()) {
                    HomePage(date: entry.date, s: s, imageAlpha: entry.configuration.mediumImageOpacity.fraction)
                        .contentShape(.interaction, RoundedRectangle(cornerRadius: 100 * s))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Inicio, fecha actual")
                #endif
            }
        case .calendar:
            action(entry.configuration.calendar, page: .calendar) {
                CalendarPage(date: entry.date, s: unit, imageAlpha: entry.configuration.mediumImageOpacity.fraction, backgroundAlpha: entry.configuration.mediumBackgroundOpacity.fraction)
                    .frame(width: 824 * unit, height: 460 * unit)
            }
        case .weather:
            action(entry.configuration.weather, page: .weather) {
                WeatherPage(s: unit, weather: entry.weather, source: entry.weatherSource, imageAlpha: entry.configuration.mediumImageOpacity.fraction, backgroundAlpha: entry.configuration.mediumBackgroundOpacity.fraction)
                    .frame(width: 824 * unit, height: 460 * unit)
            }
        }
    }

    // Apple's iOS 27 API opens the configured application directly, not GrimoireWidget.
    // An unconfigured control stays in the widget; there is no old URL relay.
    @ViewBuilder private func action<V: View>(_ shortcut: SystemShortcut?, page: Page, @ViewBuilder content: () -> V) -> some View {
        if let shortcut {
            #if GRIMOIRE_HOST
            content().contentShape(.interaction, RoundedRectangle(cornerRadius: 70))
                .buttonStyle(.plain)
                .accessibilityHint("Abrir aplicación configurada")
            #else
            Button(intent: RunSystemShortcutIntent(shortcut: shortcut)) { content().contentShape(.interaction, RoundedRectangle(cornerRadius: 70)) }
                .buttonStyle(.plain)
                .accessibilityHint("Abrir aplicación configurada")
            #endif
        } else {
            #if GRIMOIRE_HOST
            content().contentShape(.interaction, RoundedRectangle(cornerRadius: 70))
                .buttonStyle(.plain)
                .accessibilityHint("Elegí la aplicación en Editar widget")
            #else
            Button(intent: StayOnWidget()) { content().contentShape(.interaction, RoundedRectangle(cornerRadius: 70)) }
                .buttonStyle(.plain)
                .accessibilityHint("Elegí la aplicación en Editar widget")
            #endif
        }
    }
}

private struct HomePage: View {
    let date: Date
    let s: CGFloat
    let imageAlpha: Double
    var body: some View {
        ZStack(alignment: .topLeading) {
            // Original combined hello / orange disc, cropped without resampling.
            OriginalImage(name: "OriginalHome", alpha: imageAlpha)
                .frame(width: 910 * s, height: 153 * s)
                .position(x: 577 * s, y: 336.5 * s)
            VStack(alignment: .trailing, spacing: 6 * s) {
                Text(date.formatted(.dateTime.weekday(.wide).locale(spanish)))
                Text(date.formatted(.dateTime.month(.wide).locale(spanish)))
            }
            .font(.system(size: 48 * s, weight: .regular, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.75)
            .frame(width: 340 * s, alignment: .trailing)
            .position(x: 703 * s, y: 326 * s)
            Text(String(Calendar.autoupdatingCurrent.component(.day, from: date)))
                .font(.system(size: 62 * s, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
                .frame(width: 136 * s, height: 136 * s)
                .position(x: 964 * s, y: 328 * s)
        }
        .frame(width: 1164 * s, height: 652 * s)
        .accessibilityElement(children: .combine)
    }
}

private struct CalendarPage: View {
    let date: Date
    let s: CGFloat
    let imageAlpha: Double
    let backgroundAlpha: Double
    private var calendar: Calendar {
        var cal = Calendar.autoupdatingCurrent
        cal.firstWeekday = 2
        return cal
    }
    private var firstDay: Date {
        let start = calendar.startOfDay(for: date)
        let offset = (calendar.component(.weekday, from: start) + 5) % 7
        return calendar.date(byAdding: .day, value: -offset - 7, to: start) ?? start
    }
    var body: some View {
        let cal = calendar
        let start = firstDay
        let currentMonth = cal.component(.month, from: date)
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Array(["L","M","X","J","V","S","D"].enumerated()), id: \.offset) { _, letter in
                    Text(letter).foregroundStyle(.white.opacity(0.50))
                        .frame(maxWidth: .infinity)
                }
            }.frame(height: 90 * s)
            ForEach(0..<3) { row in
                HStack(spacing: 0) {
                    ForEach(0..<7) { column in
                        let day = cal.date(byAdding: .day, value: row * 7 + column, to: start) ?? start
                        let today = cal.isDate(day, inSameDayAs: date)
                        let sameMonth = cal.component(.month, from: day) == currentMonth
                        ZStack {
                            if today {
                                OriginalImage(name: "TodayRed", alpha: imageAlpha)
                                    .frame(width: 96 * s, height: 76 * s)
                            }
                            Text(String(cal.component(.day, from: day)))
                                .foregroundStyle(.white.opacity(today || sameMonth ? 1 : 0.48))
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(day.formatted(.dateTime.day().month(.wide).locale(spanish)))
                        .accessibilityAddTraits(today ? .isSelected : [])
                    }
                }
                .frame(height: 104 * s)
                .background {
                    if row == 1 { RoundedRectangle(cornerRadius: 16 * s).fill(Color.white.opacity(0.10 * backgroundAlpha)) }
                }
            }
        }
        .font(.system(size: 42 * s, weight: .medium, design: .rounded))
        .padding(.horizontal, 30 * s)
        .contentShape(Rectangle())
    }
}

private struct WeatherGlyph: View {
    let weather: WeatherReading
    let s: CGFloat
    let imageAlpha: Double
    var body: some View {
        Group {
            if let asset = ClearCondition.asset(weather.code, day: weather.isDay) {
                OriginalImage(name: asset, alpha: imageAlpha).scaledToFit()
            } else {
                Color.clear
            }
        }.frame(width: 190 * s, height: 180 * s)
    }
}

private struct WeatherPage: View {
    let s: CGFloat
    let weather: WeatherReading
    let source: String?
    let imageAlpha: Double
    let backgroundAlpha: Double
    var body: some View {
        HStack(spacing: 23 * s) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Ahora").font(.system(size: 34 * s, design: .rounded)).foregroundStyle(.white.opacity(0.70))
                Spacer(minLength: 0)
                WeatherGlyph(weather: weather, s: s, imageAlpha: imageAlpha)
                    .foregroundStyle(.white.opacity(0.65))
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                Text(WeatherReading.degrees(weather.current)).contentTransition(.numericText()).font(.system(size: 50 * s, weight: .semibold, design: .rounded))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }.padding(40 * s).frame(width: 373 * s).frame(maxHeight: .infinity)
                .background { tile }
            VStack(spacing: 21 * s) {
                smallTile("Próxima hora", weather.nextHour)
                smallTile("Mañana", weather.tomorrowHigh)
                    .accessibilityLabel("Máxima de mañana: \(WeatherReading.degrees(weather.tomorrowHigh))")
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.padding(.horizontal, 26 * s).padding(.vertical, 24 * s).contentShape(Rectangle())
        .accessibilityHint(weather.fetchedAt.map { "Pronóstico \(source == "apple" ? "Apple" : "Open-Meteo") actualizado \($0.formatted(date: .omitted, time: .shortened))" } ?? "Datos meteorológicos no disponibles")
    }
    private var tile: some View {
        RoundedRectangle(cornerRadius: 45 * s)
            .fill(Color.white.opacity(0.12 * backgroundAlpha))
            .overlay { RoundedRectangle(cornerRadius: 45 * s).strokeBorder(Color.white.opacity(0.15 * backgroundAlpha), lineWidth: 1.5 * s) }
    }
    private func smallTile(_ label: String, _ temperature: Double?) -> some View {
        VStack(alignment: .leading, spacing: 6 * s) {
            Text(label).font(.system(size: 34 * s, design: .rounded))
                .foregroundStyle(.white.opacity(0.70)).lineLimit(1).minimumScaleFactor(0.72)
            Text(WeatherReading.degrees(temperature)).contentTransition(.numericText()).font(.system(size: 50 * s, weight: .semibold, design: .rounded))
        }
        .padding(.horizontal, 55 * s)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background { tile }
    }
}

// Momentary keys, not switches. Keep the original images and selected asset.
private struct NavigationRail: View {
    let active: Page
    let s: CGFloat
    let alpha: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        VStack(spacing: 0) {
            key(.calendar, asset: "OriginalKeyCalendar", height: 176)
            key(.home, asset: "OriginalKeyHome", height: 156)
            key(.weather, asset: "OriginalKeyWeather", height: 174)
        }
    }
    private func key(_ page: Page, asset: String, height: CGFloat) -> some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: (page == .calendar ? 86 : 14) * s,
            bottomLeadingRadius: (page == .weather ? 86 : 14) * s,
            bottomTrailingRadius: (page == .weather ? 86 : 14) * s,
            topTrailingRadius: (page == .calendar ? 86 : 14) * s
        )
        #if GRIMOIRE_HOST
        return OriginalImage(name: active == page ? asset + "On" : asset, alpha: alpha)
                .frame(width: 173 * s, height: height * s)
                .contentShape(.interaction, shape)
                .contentShape(.hoverEffect, shape)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: active == page)
        .buttonStyle(.plain)
        .accessibilityLabel(page.label)
        .accessibilityAddTraits(active == page ? .isSelected : [])
        #else
        return Button(intent: SelectPage(page)) {
            OriginalImage(name: active == page ? asset + "On" : asset, alpha: alpha)
                .frame(width: 173 * s, height: height * s)
                .contentShape(.interaction, shape)
                .contentShape(.hoverEffect, shape)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: active == page)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(page.label)
        .accessibilityAddTraits(active == page ? .isSelected : [])
        #endif
    }
}

// A single registered kind exposes both sizes, with independent rendering.
private struct FamilyRoot: View {
    @Environment(\.widgetFamily) private var systemFamily
    let entry: Entry
    var surface: WidgetSurface = .original
    var previewFamily: WidgetFamily? = nil
    private var family: WidgetFamily { previewFamily ?? systemFamily }
    var body: some View {
        content.background {
            if surface != .original && family == .systemSmall {
                WidgetSurfaceLayer(surface: surface)
            } else if entry.appearance == .liquidGlass {
                // Apple's native optical material only. No image, gradients, or
                // simulated blur. WidgetKit may decline to composite this effect.
                Color.clear
                    .glassEffect(.clear, in: ContainerRelativeShape())
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
    @ViewBuilder private var content: some View {
        if family == .systemSmall {
            switch entry.configuration.design {
            case .glass:
                GlassSmallView(forecast: entry.glass, shortcut: entry.configuration.home, appearance: entry.appearance)
            case .clear:
                ClearSmallView(date: entry.date, forecast: entry.glass, shortcut: entry.configuration.home, surface: surface)
            case .album:
                AlbumSmallView(photo: entry.albumPhoto, albumSelected: entry.configuration.album != nil,
                    weather: entry.glass.current, appearance: entry.appearance,
                    shortcut: entry.configuration.albumAction,
                    clockShortcut: entry.configuration.albumClockAction,
                    weatherShortcut: entry.configuration.albumWeatherAction,
                    outerOpacity: entry.configuration.albumOuterOpacity.fraction,
                    innerOpacity: entry.configuration.albumInnerOpacity.fraction)
            case .animated:
                ClearSmall21View(date: entry.date, page: entry.smallPage, weather: entry.glass.current,
                    todayLow: entry.todayLow, battery: entry.battery, activity: entry.activity,
                    configuration: entry.configuration, surface: surface)
            }
        } else {
            ClearView(entry: entry)
        }
    }
}

// Each catalog entry has one size. Rendering and configuration stay shared.
#if !GRIMOIRE_HOST
struct GrimoireWidget: Widget {
    init() { GWInstallGlassDescriptorHook() }
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidget", intent: ClearConfiguration.self, provider: Provider()) { entry in
            FamilyRoot(entry: entry)
        }
        .configurationDisplayName("Clásico")
        .description("Cuatro diseños pequeños configurables, incluido Álbum.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}

private struct GrimoireMediumWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetMedium", intent: ClearConfiguration.self, provider: Provider()) { entry in
            FamilyRoot(entry: entry)
        }
        .configurationDisplayName("Panorama")
        .description("Medium original con apariencia global configurable.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}

// Dedicated album configuration: other widgets retain their original identifiers,
// timeline provider and appearance settings. The dedicated kind requests the
// existing transparent descriptor without the shared SwiftUI glass overlay.
struct AlbumWidgetConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Álbum"
    @Parameter(title: "Álbum de Fotos") var album: AlbumEntity?
    @Parameter(title: "Abrir Fotos") var albumAction: SystemShortcut?
    @Parameter(title: "Abrir Reloj") var albumClockAction: SystemShortcut?
    @Parameter(title: "Abrir Clima") var albumWeatherAction: SystemShortcut?
    @Parameter(title: "Rotación de fotos", default: .halfHour) var albumRotation: AlbumRotation
    @Parameter(title: "Opacidad de foto", default: .ninetyFive) var albumOpacity: AlbumOpacity
    @Parameter(title: "Opacidad del borde exterior", default: .ninety) var albumOuterOpacity: AlbumOpacity
    @Parameter(title: "Opacidad del borde interior", default: .full) var albumInnerOpacity: AlbumOpacity
    @Parameter(title: "Orden de fotos", default: .shuffled) var albumOrder: AlbumOrder
    static var parameterSummary: some ParameterSummary {
        Summary {
            \.$album
            \.$albumRotation
            \.$albumOpacity
            \.$albumOuterOpacity
            \.$albumInnerOpacity
            \.$albumOrder
            \.$albumAction
                        \.$albumClockAction
                        \.$albumWeatherAction
        }
    }
    init() {}
    fileprivate func asClearConfiguration() -> ClearConfiguration {
        var c = ClearConfiguration()
        c.design = .album
        c.album = album
        c.albumAction = albumAction
        c.albumClockAction = albumClockAction
        c.albumWeatherAction = albumWeatherAction
        c.albumRotation = albumRotation
        c.albumOpacity = albumOpacity
        c.albumOuterOpacity = albumOuterOpacity
        c.albumInnerOpacity = albumInnerOpacity
        c.albumOrder = albumOrder
        return c
    }
}

private struct DedicatedAlbumProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: Date(), page: .home, weather: .empty, glass: .empty,
              configuration: AlbumWidgetConfiguration().asClearConfiguration())
    }
    func snapshot(for configuration: AlbumWidgetConfiguration, in context: Context) async -> Entry {
        await Provider().snapshot(for: configuration.asClearConfiguration(), in: context)
    }
    func timeline(for configuration: AlbumWidgetConfiguration, in context: Context) async -> Timeline<Entry> {
        await Provider().timeline(for: configuration.asClearConfiguration(), in: context)
    }
}

private struct DedicatedAlbumWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetAlbum", intent: AlbumWidgetConfiguration.self, provider: DedicatedAlbumProvider()) { entry in
            AlbumSmallView(photo: entry.albumPhoto, albumSelected: entry.configuration.album != nil,
                           weather: entry.glass.current, appearance: .clear,
                           shortcut: entry.configuration.albumAction,
                    clockShortcut: entry.configuration.albumClockAction,
                    weatherShortcut: entry.configuration.albumWeatherAction,
                    outerOpacity: entry.configuration.albumOuterOpacity.fraction,
                    innerOpacity: entry.configuration.albumInnerOpacity.fraction)
        }
        .configurationDisplayName("Álbum")
        .description("Fotos, reloj y clima. Fondo transparente solicitado de forma independiente.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}

// Separate album kind: iOS owns the outer material; shared artwork draws only the inner ring.
struct AlbumGlassConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Álbum Liquid Glass"
    @Parameter(title: "Álbum de Fotos") var album: AlbumEntity?
    @Parameter(title: "Abrir Fotos") var albumAction: SystemShortcut?
    @Parameter(title: "Abrir Reloj") var albumClockAction: SystemShortcut?
    @Parameter(title: "Abrir Clima") var albumWeatherAction: SystemShortcut?
    @Parameter(title: "Rotación de fotos", default: .halfHour) var albumRotation: AlbumRotation
    @Parameter(title: "Opacidad de foto", default: .ninetyFive) var albumOpacity: AlbumOpacity
    @Parameter(title: "Opacidad del borde interior", default: .full) var albumInnerOpacity: AlbumOpacity
    @Parameter(title: "Orden de fotos", default: .shuffled) var albumOrder: AlbumOrder
    static var parameterSummary: some ParameterSummary {
        Summary {
            \.$album
            \.$albumRotation
            \.$albumOpacity
            \.$albumInnerOpacity
            \.$albumOrder
            \.$albumAction
                        \.$albumClockAction
                        \.$albumWeatherAction
        }
    }
    init() {}
    fileprivate func asClearConfiguration() -> ClearConfiguration {
        var c = ClearConfiguration()
        c.design = .album
        c.album = album
        c.albumAction = albumAction
        c.albumClockAction = albumClockAction
        c.albumWeatherAction = albumWeatherAction
        c.albumRotation = albumRotation
        c.albumOpacity = albumOpacity
        c.albumOuterOpacity = .zero
        c.albumInnerOpacity = albumInnerOpacity
        c.albumOrder = albumOrder
        return c
    }
}

private struct AlbumGlassProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: Date(), page: .home, weather: .empty, glass: .empty,
              configuration: AlbumGlassConfiguration().asClearConfiguration())
    }
    func snapshot(for configuration: AlbumGlassConfiguration, in context: Context) async -> Entry {
        await Provider().snapshot(for: configuration.asClearConfiguration(), in: context)
    }
    func timeline(for configuration: AlbumGlassConfiguration, in context: Context) async -> Timeline<Entry> {
        await Provider().timeline(for: configuration.asClearConfiguration(), in: context)
    }
}

private struct AlbumGlassWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetAlbumGlass", intent: AlbumGlassConfiguration.self, provider: AlbumGlassProvider()) { entry in
            AlbumSmallView(photo: entry.albumPhoto, albumSelected: entry.configuration.album != nil,
                           weather: entry.glass.current, appearance: .liquidGlass,
                           shortcut: entry.configuration.albumAction,
                    clockShortcut: entry.configuration.albumClockAction,
                    weatherShortcut: entry.configuration.albumWeatherAction,
                    outerOpacity: 0,
                    innerOpacity: entry.configuration.albumInnerOpacity.fraction)
        }
        .configurationDisplayName("Álbum Glass")
        .description("Fotos, reloj y clima. Material de fondo nativo de iOS, sin marco exterior dibujado.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}

private struct AlbumGlassOvalWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetAlbumGlassOval", intent: AlbumGlassConfiguration.self, provider: AlbumGlassProvider()) { entry in
            AlbumSmallView(photo: entry.albumPhoto, albumSelected: entry.configuration.album != nil,
                           weather: entry.glass.current, appearance: .liquidGlass,
                           shortcut: entry.configuration.albumAction,
                    clockShortcut: entry.configuration.albumClockAction,
                    weatherShortcut: entry.configuration.albumWeatherAction,
                    outerOpacity: 0,
                    innerOpacity: entry.configuration.albumInnerOpacity.fraction,
                    clockOval: true)
        }
        .configurationDisplayName("Álbum Glass Oval")
        .description("Fotos, reloj en cápsula interior y clima. Material de fondo nativo de iOS.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}

// Opt-in variant: same layouts, intents and data; fixed transparent descriptor
// as in the dedicated album. Existing placed widgets keep their preferences.
private struct NativeGrimoireWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetNative", intent: ClearConfiguration.self, provider: Provider()) { entry in
            FamilyRoot(entry: fixedSurfaceEntry(entry))
        }
        .configurationDisplayName("Clásico Transparente")
        .description("Cuatro diseños pequeños con transparencia nativa fija.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}

private struct NativeGrimoireMediumWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetNativeMedium", intent: ClearConfiguration.self, provider: Provider()) { entry in
            FamilyRoot(entry: fixedSurfaceEntry(entry))
        }
        .configurationDisplayName("Panorama Transparente")
        .description("Medium original con transparencia nativa fija.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}

// Full-bleed pearl RGBA surface replaces the old frame for Crystal only.
#endif

private struct CrystalSurface: View {
    let alpha: Double
    var body: some View {
        if let url = WidgetArtwork.bundle.url(forResource: "CrystalMediumSurface", withExtension: "png"),
           let image = UIImage(contentsOfFile: url.path) {
            Image(uiImage: image)
                .resizable()
                .widgetAccentedRenderingMode(.fullColor)
                .opacity(alpha)
        } else {
            Color.clear
        }
    }
}

// Medium original only; no effect on existing widget kinds or appearance preferences.
#if !GRIMOIRE_HOST
private struct CrystalMediumWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetCrystalMedium", intent: ClearConfiguration.self, provider: Provider()) { entry in
            ClearView(entry: crystalEntry(entry), crystal: true)
        }
        .configurationDisplayName("Panorama Crystal")
        .description("Medium original con superficie perlada translúcida y reflejos suaves.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
    private func crystalEntry(_ entry: Entry) -> Entry {
        var copy = entry
        copy.forceNativeClear = true
        return copy
    }
}

// Fixed opt-in descriptors: global appearance remains independent.
private func fixedSurfaceEntry(_ entry: Entry) -> Entry {
    var copy = entry
    copy.forceNativeClear = true
    return copy
}

private struct SurfaceAlbumRoot: View {
    let entry: Entry
    let surface: WidgetSurface
    let oval: Bool
    var body: some View {
        let c = entry.configuration
        AlbumSmallView(photo: entry.albumPhoto, albumSelected: c.album != nil,
                       weather: entry.glass.current, appearance: .clear,
                       shortcut: c.albumAction,
                       clockShortcut: c.albumClockAction,
                       weatherShortcut: c.albumWeatherAction,
                       outerOpacity: 0,
                       innerOpacity: c.albumInnerOpacity.fraction,
                       clockOval: oval)
            .background { WidgetSurfaceLayer(surface: surface) }
    }
}

private struct CrystalSmallWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetCrystalSmall", intent: ClearConfiguration.self, provider: Provider()) { entry in
            FamilyRoot(entry: fixedSurfaceEntry(entry), surface: .crystal)
        }
        .configurationDisplayName("Clásico Crystal")
        .description("Cuatro diseños pequeños configurables con la superficie seleccionada.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}

private struct AlbumCrystalWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetAlbumCrystal", intent: AlbumGlassConfiguration.self, provider: AlbumGlassProvider()) { entry in
            SurfaceAlbumRoot(entry: entry, surface: .crystal, oval: false)
        }
        .configurationDisplayName("Álbum Crystal")
        .description("Fotos, reloj y clima; acciones y opacidad de foto conservadas.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}

private struct AlbumCrystalOvalWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GrimoireWidgetAlbumCrystalOval", intent: AlbumGlassConfiguration.self, provider: AlbumGlassProvider()) { entry in
            SurfaceAlbumRoot(entry: entry, surface: .crystal, oval: true)
        }
        .configurationDisplayName("Álbum Crystal Oval")
        .description("Fotos, reloj y clima; acciones y opacidad de foto conservadas.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(true)
    }
}

// Keep the registry grouped by family and by design. The sub-bundles
// avoid result-builder arity limits; no additional extension is required.
// Match the standalone widget extension's direct registration for the original
// Glass variants. Retain the complete current catalog and all stable kind IDs.
private struct SurfaceVariantsBundle: WidgetBundle {
    var body: some Widget {
        CrystalSmallWidget()
        AlbumCrystalWidget()
        AlbumCrystalOvalWidget()
        Medium04CrystalWidget()
        GrimoireMediumWidget()
        NativeGrimoireMediumWidget()
        SmallInfoBundle().body
    }
}

@main
struct GrimoireWidgetsBundle: WidgetBundle {
    init() { GWInstallGlassDescriptorHook() }
    var body: some Widget {
        GrimoireWidget()
        DedicatedAlbumWidget()
        AlbumGlassWidget()
        AlbumGlassOvalWidget()
        Medium04GrimoireWidget()
        Medium04GlassWidget()
        NativeGrimoireWidget()
        CrystalMediumWidget()
        SurfaceVariantsBundle().body
    }
}

#endif

#if GRIMOIRE_HOST
/// Uses the production widget views and bundled artwork, never its provider,
/// permissions, network, persistent navigation, or live photo library.
@MainActor enum ClassicWidgetPreview {
    @ViewBuilder static func render(_ kind: WidgetPreviewKind) -> some View {
        let sample = WidgetPreviewSample.now
        let config = ClearConfiguration()
        let original = Entry(date: sample, page: .home, weather: WidgetPreviewSample.weather,
                             glass: WidgetPreviewSample.forecast, configuration: config,
                             forceNativeClear: kind == .classicClear || kind == .panoramaClear || kind == .classicCrystal || kind == .panoramaCrystal)
        switch kind {
        case .classic, .classicClear, .classicCrystal:
            FamilyRoot(entry: original, surface: kind == .classicCrystal ? .crystal : .original, previewFamily: .systemSmall)
        case .panorama, .panoramaClear, .panoramaCrystal:
            if kind == .panoramaCrystal { ClearView(entry: original, crystal: true) }
            else { FamilyRoot(entry: original, previewFamily: .systemMedium) }
        case .album, .albumGlass, .albumGlassOval, .albumCrystal, .albumCrystalOval:
            AlbumSmallView(photo: WidgetPreviewSample.photo, albumSelected: true,
                weather: WidgetPreviewSample.weather,
                appearance: kind == .albumGlass || kind == .albumGlassOval ? .liquidGlass : .clear,
                shortcut: nil, clockShortcut: nil, weatherShortcut: nil,
                outerOpacity: kind == .album ? 0.9 : 0, innerOpacity: 1,
                clockOval: kind == .albumGlassOval || kind == .albumCrystalOval)
                .background {
                    if kind == .albumCrystal || kind == .albumCrystalOval { WidgetSurfaceLayer(surface: .crystal) }
                }
        default: Color.clear
        }
    }
}
#endif
