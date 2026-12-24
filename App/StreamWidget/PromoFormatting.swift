import StreamEvents
import SwiftUI

/// Draws styled promo text as it looks in the widget, and drops every other kind of formatting.
struct PromoFormatting: AttributedTextFormattingDefinition {
    struct Scope: AttributeScope {
        let promoColor: PromoColorAttribute
        let promoWeight: PromoWeightAttribute
        let foregroundColor: AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute
        let font: AttributeScopes.SwiftUIAttributes.FontAttribute
    }

    let font: WidgetFont
    let size: CGFloat

    var body: some AttributedTextFormattingDefinition<Scope> {
        ColorFromPromo()
        FontFromPromo(font: font, size: size)
    }
}

private struct ColorFromPromo: AttributedTextValueConstraint {
    typealias Scope = PromoFormatting.Scope
    typealias AttributeKey = AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute

    func constrain(_ container: inout Attributes) {
        container.foregroundColor = container[PromoColorAttribute.self].color
    }
}

private struct FontFromPromo: AttributedTextValueConstraint {
    typealias Scope = PromoFormatting.Scope
    typealias AttributeKey = AttributeScopes.SwiftUIAttributes.FontAttribute
    let font: WidgetFont
    let size: CGFloat

    func constrain(_ container: inout Attributes) {
        container.font = font.font(size: size, weight: (container[PromoWeightAttribute.self] ?? .standard).fontWeight)
    }
}

extension PromoLine {
    /// The line with its colors and weights, in the font of the view that shows it.
    var label: Text {
        spans.reduce(Text(verbatim: "")) { result, span in
            Text("\(result)\(Text(span.text).fontWeight(span.weight.fontWeight).foregroundStyle(span.color.color))")
        }
    }
}

extension PromoColor? {
    /// Picked to stay readable on the dark widget.
    var color: Color {
        switch self {
        case nil: .white
        case .red: Color(red: 1, green: 0.45, blue: 0.43)
        case .orange: Color(red: 1, green: 0.64, blue: 0.3)
        case .yellow: Color(red: 1, green: 0.85, blue: 0.3)
        case .green: Color(red: 0.45, green: 0.9, blue: 0.5)
        case .blue: Color(red: 0.45, green: 0.72, blue: 1)
        case .purple: Color(red: 0.72, green: 0.55, blue: 1)
        case .pink: Color(red: 1, green: 0.55, blue: 0.8)
        }
    }

    var title: String { self?.rawValue.capitalized ?? "White" }
}

extension PromoWeight {
    var fontWeight: Font.Weight {
        switch self {
        case .regular: .regular
        case .semibold: .semibold
        case .bold: .bold
        }
    }

    var title: String { rawValue.capitalized }
}
