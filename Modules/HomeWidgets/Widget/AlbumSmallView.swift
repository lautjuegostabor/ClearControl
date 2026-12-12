import SwiftUI
import WidgetKit
import Photos
import UIKit
import CoreText
import AppIntents

// No app-group entitlement, no access to another app's sandbox, no system mutation.
// PhotoKit reads the authorized album in the extension itself.
enum AlbumPhotoSource {
    static func image(album: AlbumEntity?, date: Date, rotation: AlbumRotation, order: AlbumOrder) async -> UIImage? {
        guard AlbumLibrary.authorized, let album,
              let collection = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [album.id], options: nil).firstObject else { return nil }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        let assets = PHAsset.fetchAssets(in: collection, options: options)
        guard assets.count > 0 else { return nil }
        let selected = AlbumSchedule.index(slot: AlbumSchedule.slot(date, seconds: rotation.seconds), count: assets.count, shuffled: order == .shuffled, albumID: album.id)
        let request = PHImageRequestOptions()
        request.deliveryMode = .highQualityFormat
        request.resizeMode = .exact
        request.isNetworkAccessAllowed = true
        request.isSynchronous = false
        // Bound the whole request. iCloud-only images must not stall WidgetKit.
        return await withCheckedContinuation { continuation in
            let pending = AlbumImageRequest(continuation: continuation)
            let id = PHImageManager.default().requestImage(for: assets.object(at: selected),
                targetSize: CGSize(width: 512, height: 512), contentMode: .aspectFill, options: request) { image, info in
                if (info?[PHImageResultIsDegradedKey] as? Bool) == true {
                    pending.remember(image)
                    return
                }
                pending.finish(image)
            }
            pending.setID(id)
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 3) { pending.finish(nil) }
        }
    }
}

private final class AlbumImageRequest: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<UIImage?, Never>?
    private var requestID: PHImageRequestID?
    private var degraded: UIImage?
    init(continuation: CheckedContinuation<UIImage?, Never>) { self.continuation = continuation }
    func setID(_ id: PHImageRequestID) {
        lock.lock()
        let alreadyFinished = continuation == nil
        if !alreadyFinished { requestID = id }
        lock.unlock()
        if alreadyFinished { PHImageManager.default().cancelImageRequest(id) }
    }
    func remember(_ image: UIImage?) {
        lock.lock(); defer { lock.unlock() }
        if continuation != nil, let image { degraded = image }
    }
    func finish(_ image: UIImage?) {
        lock.lock()
        guard let c = continuation else { lock.unlock(); return }
        continuation = nil
        let output = image ?? degraded
        degraded = nil
        let id = requestID
        lock.unlock()
        if let id { PHImageManager.default().cancelImageRequest(id) }
        c.resume(returning: output)
    }
}

private enum AlbumTypography {
    static let registered: Void = {
        if let url = WidgetArtwork.bundle.url(forResource: "Dosis-Bold", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()
    static func font(_ size: CGFloat) -> Font {
        _ = registered
        return .custom("Dosis-Bold", fixedSize: size)
    }
}

// Draw the photo into an RGBA surface, preserving alpha before WidgetKit
// serializes the image. No wallpaper, black matte, or opaque intermediate.
enum AlbumPhotoAlpha {
    static func apply(_ image: UIImage?, opacity: Double) -> UIImage? {
        guard let image else { return nil }
        let fraction = min(1, max(0, opacity))
        if fraction == 1 { return image }
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = 1
        format.preferredRange = .standard
        let size = CGSize(width: 512, height: 512)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let factor = max(size.width / max(1,image.size.width), size.height / max(1,image.size.height))
            let w = image.size.width * factor, h = image.size.height * factor
            image.draw(in: CGRect(x:(size.width-w)/2,y:(size.height-h)/2,width:w,height:h),
                       blendMode: .normal, alpha: CGFloat(fraction))
        }
    }
}

// Rasterize only the decorative ring, never the photo or its alpha.
// Full-color image rendering preserves the chosen dark colors in accented mode.
private enum AlbumFrameArt {
    static let clockCapsule: UIImage = {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = 3
        format.preferredRange = .standard
        let size = CGSize(width: 80, height: 37)
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let path = UIBezierPath(roundedRect: CGRect(x: 0.75, y: 0.75, width: 78.5, height: 35.5), cornerRadius: 17.75)
            UIColor(red: 26.0/255, green: 27.0/255, blue: 33.0/255, alpha: 0.85).setFill()
            path.fill()
            UIColor(red: 30.0/255, green: 34.0/255, blue: 42.0/255, alpha: 1).setStroke()
            path.lineWidth = 1.5
            path.stroke()
        }
    }()

    // Separate, non-overlapping RGBA bands. Use the same native concentric
    // shape paths for the photo and both rings, not guessed corner radii.
    static func image(outer: Double, inner: Double, photoPath: Path, innerPath: Path,
                      side: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = 3
        format.preferredRange = .standard
        let size = CGSize(width: side, height: side)
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext
            let bounds = CGRect(origin: .zero, size: size)
            // Outer band fills the square up to the photo boundary.
            // SpringBoard clips the square to the real widget silhouette.
            if outer > 0 {
                context.addRect(bounds)
                context.addPath(photoPath.cgPath)
                context.setFillColor(UIColor(red: 30.0/255, green: 34.0/255, blue: 42.0/255, alpha: CGFloat(outer)).cgColor)
                context.drawPath(using: .eoFill)
            }
            // Inner band has no overlap with the outer band or center.
            context.addPath(photoPath.cgPath)
            context.addPath(innerPath.cgPath)
            context.setFillColor(UIColor(red: 26.0/255, green: 27.0/255, blue: 33.0/255, alpha: CGFloat(inner)).cgColor)
            context.drawPath(using: .eoFill)
        }
    }
}

struct AlbumSmallView: View {
    let photo: UIImage?
    let albumSelected: Bool
    let weather: WeatherReading
    let appearance: WidgetAppearance
    let shortcut: SystemShortcut?
    let clockShortcut: SystemShortcut?
    let weatherShortcut: SystemShortcut?
    let outerOpacity: Double
    let innerOpacity: Double
    var clockOval = false

    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height) / 260
            artwork(s)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .foregroundStyle(.white)
        .containerBackground(for: .widget) { Color.clear }
    }

    @ViewBuilder
    private func action<V: View>(_ shortcut: SystemShortcut?, label: String,
                                 @ViewBuilder content: () -> V) -> some View {
        Group {
            if let shortcut {
                #if GRIMOIRE_HOST
                content().contentShape(.interaction, Rectangle())
                #else
                Button(intent: RunSystemShortcutIntent(shortcut: shortcut)) {
                    content().contentShape(.interaction, Rectangle())
                }
                #endif
            } else {
                #if GRIMOIRE_HOST
                content().contentShape(.interaction, Rectangle())
                #else
                Button(intent: StayOnGlassSmall()) {
                    content().contentShape(.interaction, Rectangle())
                }
                #endif
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityHint(shortcut == nil ? "Elegí la aplicación en Editar widget" : "Abrir aplicación configurada")
    }

    private func artwork(_ s: CGFloat) -> some View {
        let side: CGFloat = 248*s
        let photoInset: CGFloat = 6*s
        let innerWidth: CGFloat = 5.5*s
        let bounds = CGRect(x: 0, y: 0, width: 260*s, height: 260*s)
        let nativePhoto = ContainerRelativeShape().inset(by: photoInset).path(in: bounds)
        let nativeInner = ContainerRelativeShape().inset(by: photoInset + innerWidth).path(in: bounds)
        // Manual path resolution can lack WidgetKit's container environment.
        // Never allow a rectangular/empty fallback to disagree with the photo clip.
        func isRounded(_ path: Path, inset: CGFloat) -> Bool {
            let target = bounds.insetBy(dx: inset, dy: inset)
            let box = path.boundingRect
            return !path.isEmpty
                && abs(box.minX - target.minX) < s
                && abs(box.minY - target.minY) < s
                && abs(box.width - target.width) < s
                && abs(box.height - target.height) < s
                && path.contains(CGPoint(x: target.midX, y: target.midY))
                && !path.contains(CGPoint(x: target.minX + 0.5*s, y: target.minY + 0.5*s))
        }
        let useNative = isRounded(nativePhoto, inset: photoInset)
            && isRounded(nativeInner, inset: photoInset + innerWidth)
        let fallback = RoundedRectangle(cornerRadius: 45*s, style: .continuous)
        let photoPath = useNative ? nativePhoto : fallback.inset(by: photoInset).path(in: bounds)
        let innerPath = useNative ? nativeInner : fallback.inset(by: photoInset + innerWidth).path(in: bounds)
        let ring = AlbumFrameArt.image(outer: outerOpacity, inner: innerOpacity,
                                       photoPath: photoPath, innerPath: innerPath,
                                       side: 260*s)
        return ZStack {
            ZStack {
                if let photo {
                    Image(uiImage: photo)
                        .resizable()
                        .widgetAccentedRenderingMode(.fullColor)
                        .scaledToFill()
                        .frame(width: side, height: side)
                        .clipped()
                } else {
                    VStack(spacing: 5*s) {
                        Image(systemName: "photo.on.rectangle").font(.system(size: 30*s))
                        Text(albumSelected ? "Foto no disponible" : "Elegí un álbum")
                            .font(.system(size: 12*s, weight: .medium))
                    }.foregroundStyle(.white.opacity(0.75))
                }
            }
            .frame(width: side, height: side)
            .frame(width: 260*s, height: 260*s)
            .clipShape(photoPath)
            .position(x: 130*s, y: 130*s)
            .accessibilityHidden(true)
            Image(uiImage: ring)
                .resizable()
                .widgetAccentedRenderingMode(.fullColor)
                .frame(width: 260*s, height: 260*s)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            // Four non-overlapping hit rectangles, three actions. The large
            // photo zone and the gap between the labels both open Photos.
            // No nested buttons or shared default widget URL.
            VStack(spacing: 0) {
                if clockOval {
                    HStack(spacing: 0) {
                        action(clockShortcut, label: "Abrir Reloj") {
                            ZStack {
                                Color.clear
                        // One fixed, centered capsule and one text layout of identical size.
                        // Native live-date text otherwise inherits a leading paragraph alignment
                        // when WidgetKit redraws proportional digits.
                        ZStack(alignment: .center) {
                            Image(uiImage: AlbumFrameArt.clockCapsule)
                                .resizable()
                                .widgetAccentedRenderingMode(.fullColor)
                                .frame(width: 80*s, height: 37*s)
                                .accessibilityHidden(true)
                            Text(.currentDate, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Locale(identifier: "es_AR")))
                                .font(AlbumTypography.font(26*s))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .multilineTextAlignment(.center)
                                .frame(width: 80*s, height: 37*s, alignment: .center)
                        }
                        .frame(width: 80*s, height: 37*s, alignment: .center)
                        .position(x: 61*s, y: 55*s)

                            }
                            .frame(width: 112*s, height: 86*s)
                        }
                        action(shortcut, label: "Abrir Fotos") {
                            Color.clear.frame(width: 148*s, height: 86*s)
                        }
                    }
                    action(shortcut, label: "Abrir Fotos") {
                        Color.clear.frame(width: 260*s, height: 88*s)
                    }
                } else {
                    action(shortcut, label: "Abrir Fotos") {
                        Color.clear.frame(width: 260*s, height: 174*s)
                    }
                }
                HStack(spacing: 0) {
                    if clockOval {
                        action(shortcut, label: "Abrir Fotos") {
                            Color.clear.frame(width: 112*s, height: 86*s)
                        }
                    } else {
                        action(clockShortcut, label: "Abrir Reloj") {
                            ZStack {
                                Color.clear
                                Text(.currentDate, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Locale(identifier: "es_AR")))
                                    .font(AlbumTypography.font(30*s))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .frame(width: 77*s, alignment: .leading)
                                    .shadow(color: .black.opacity(0.85), radius: 1.5*s, x: 0, y: 1*s)
                                    .shadow(color: .black.opacity(0.45), radius: 4*s, x: 0, y: 1*s)
                                    .position(x: 71.5*s, y: 31*s)
                            }
                            .frame(width: 112*s, height: 86*s)
                        }
                    }
                    action(shortcut, label: "Abrir Fotos") {
                        Color.clear.frame(width: 54*s, height: 86*s)
                    }
                    if weather.current != nil {
                        action(weatherShortcut, label: "Abrir Clima") {
                            VStack(spacing: 1*s) {
                                weatherIcon.frame(width: 35*s, height: 35*s)
                                    .shadow(color: .black.opacity(0.80), radius: 1.5*s, x: 0, y: 1*s)
                                    .shadow(color: .black.opacity(0.40), radius: 4*s, x: 0, y: 1*s)
                                Text(WeatherReading.degrees(weather.current))
                                    .font(AlbumTypography.font(26*s))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                    .shadow(color: .black.opacity(0.85), radius: 1.5*s, x: 0, y: 1*s)
                                    .shadow(color: .black.opacity(0.45), radius: 4*s, x: 0, y: 1*s)
                            }
                            .frame(width: 64*s)
                            .frame(width: 94*s, height: 86*s, alignment: .bottomLeading)
                            .offset(x: 2*s, y: -22*s)
                            .frame(width: 94*s, height: 86*s)
                        }
                    } else {
                        action(shortcut, label: "Abrir Fotos") {
                            Color.clear.frame(width: 94*s, height: 86*s)
                        }
                    }
                }
            }
            .frame(width: 260*s, height: 260*s)
        }
        .frame(width: 260*s, height: 260*s)
    }
    @ViewBuilder private var weatherIcon: some View {
        if let name = AlbumWeatherGlyph.asset(condition: weather.appleCondition, code: weather.code, day: weather.isDay),
           let url = WidgetArtwork.bundle.url(forResource: "AlbumWeather-" + name, withExtension: "png"),
           let image = UIImage(contentsOfFile: url.path) {
            Image(uiImage: image).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit()
        } else {
            Image(systemName: weather.symbol).resizable().scaledToFit()
        }
    }
}
