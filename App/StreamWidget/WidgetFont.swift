import AppKit
import SwiftUI

/// The typeface the widget's text uses.
enum WidgetFont: Hashable {
    case monospaced, standard, rounded, serif
    case installed(family: String)

    static let system: [WidgetFont] = [.monospaced, .standard, .rounded, .serif]
    private static let familyPrefix = "family:"

    @MainActor
    static var installed: [WidgetFont] {
        NSFontManager.shared.availableFontFamilies.map { .installed(family: $0) }
    }

    /// Reads a saved font. Fails for a family that's no longer installed.
    @MainActor
    init?(identifier: String) {
        guard let font = (Self.system + Self.installed).first(where: { $0.identifier == identifier }) else { return nil }
        self = font
    }

    var identifier: String {
        switch self {
        case .monospaced: "monospaced"
        case .standard: "standard"
        case .rounded: "rounded"
        case .serif: "serif"
        case .installed(let family): Self.familyPrefix + family
        }
    }

    var title: String {
        switch self {
        case .monospaced: "Monospaced"
        case .standard: "Standard"
        case .rounded: "Rounded"
        case .serif: "Serif"
        case .installed(let family): family
        }
    }

    func font(size: CGFloat, weight: Font.Weight) -> Font {
        switch self {
        case .monospaced: .system(size: size, weight: weight, design: .monospaced)
        case .standard: .system(size: size, weight: weight)
        case .rounded: .system(size: size, weight: weight, design: .rounded)
        case .serif: .system(size: size, weight: weight, design: .serif)
        case .installed(let family): .custom(family, fixedSize: size).weight(weight)
        }
    }
}

extension EnvironmentValues {
    @Entry var widgetFont = WidgetFont.monospaced
    /// How much larger than usual to draw the widget's text and everything sized to match it.
    @Entry var widgetScale: CGFloat = 1
}

extension View {
    /// Uses the widget's typeface, with a size that grows with the widget's scale.
    func widgetFont(size: CGFloat, weight: Font.Weight) -> some View {
        modifier(ScaledWidgetFont(size: size, weight: weight))
    }
}

private struct ScaledWidgetFont: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    @Environment(\.widgetFont) private var font
    @Environment(\.widgetScale) private var scale

    func body(content: Content) -> some View {
        content.font(font.font(size: size * scale, weight: weight))
    }
}
