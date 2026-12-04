import SwiftUI
import UIKit

// Assets downloaded from the official Icons8 renderer at build time.
// Original control glyphs are exported separately from the existing catalog.
struct PlumpyIcon: View {
    @Environment(\.colorScheme) private var scheme
    let name: String
    var size: CGFloat
    var lightInk: Bool?
    init(_ name: String, size: CGFloat = 24, lightInk: Bool? = nil) {
        self.name = name; self.size = size; self.lightInk = lightInk
    }
    var body: some View {
        let light = lightInk ?? (scheme == .dark)
        let key = name.replacingOccurrences(of: ".", with: "_")
        let path = "ui-" + key + (light ? "-white" : "-black")
        Group {
            if let url = Bundle.main.url(forResource: path, withExtension: "png"),
               let bitmap = UIImage(contentsOfFile: url.path) {
                Image(uiImage: bitmap).resizable().interpolation(.high).scaledToFit()
            } else {
                Image(systemName: name.hasPrefix("cc_") ? "circle" : name).resizable().scaledToFit()
            }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}
struct PlumpyLabel: View {
    let title: String
    let icon: String
    init(_ title: String, icon: String) { self.title = title; self.icon = icon }
    var body: some View {
        HStack(spacing: 9) {
            PlumpyIcon(icon)
            Text(title)
        }
    }
}

// Use an explicit contrast-safe switch instead of the inherited white tint.
// The knob and track remain distinguishable in both system appearances.
struct GrimoireToggleStyle: ToggleStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 12) {
                configuration.label
                Spacer(minLength: 8)
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule().fill(configuration.isOn ? (scheme == .dark ? Color.white : Color(white: 0.12)) : Color(white: 0.43))
                    Circle().fill(configuration.isOn && scheme == .dark ? Color(white: 0.12) : .white)
                        .frame(width: 23, height: 23).padding(3)
                }.frame(width: 51, height: 29)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .opacity(enabled ? 1 : 0.48)
            .accessibilityValue(configuration.isOn ? "Activado" : "Desactivado")
    }
}
