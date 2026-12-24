import Foundation

/// A color that part of a promo can have. Text without one is white.
public enum PromoColor: String, Codable, CaseIterable, Sendable {
    case red, orange, yellow, green, blue, purple, pink
}

public enum PromoWeight: String, Codable, CaseIterable, Sendable {
    case regular, semibold, bold

    /// The weight of text that has none set.
    public static let standard = bold
}

/// Carries a color through styled text while a promo is being written.
public enum PromoColorAttribute: CodableAttributedStringKey {
    public typealias Value = PromoColor
    public static let name = "StreamWidget.PromoColor"
}

/// Carries a weight through styled text while a promo is being written.
public enum PromoWeightAttribute: CodableAttributedStringKey {
    public typealias Value = PromoWeight
    public static let name = "StreamWidget.PromoWeight"
}
