import Foundation

/// One line of a promo, in pieces that each have their own style.
public struct PromoLine: Codable, Hashable, Sendable {
    public struct Span: Codable, Hashable, Sendable {
        public let text: String
        public let color: PromoColor?
        public let weight: PromoWeight

        public init(text: String, color: PromoColor? = nil, weight: PromoWeight = .standard) {
            self.text = text
            self.color = color
            self.weight = weight
        }
    }

    public let spans: [Span]

    public var text: String { spans.map(\.text).joined() }

    public init(spans: [Span]) {
        self.spans = spans
    }

    fileprivate init(_ text: AttributedSubstring) {
        spans = text.runs[PromoColorAttribute.self, PromoWeightAttribute.self].map { color, weight, range in
            Span(text: String(text[range].characters), color: color, weight: weight ?? .standard)
        }
    }

    fileprivate var styledText: AttributedString {
        spans.reduce(into: AttributedString()) { result, span in
            var piece = AttributedString(span.text)
            piece[PromoColorAttribute.self] = span.color
            piece[PromoWeightAttribute.self] = span.weight
            result += piece
        }
    }
}

/// A promo for the widget's header, which shows its lines one at a time.
public struct PromoMessage: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public let lines: [PromoLine]

    /// The whole promo with its styles, for editing.
    public var text: AttributedString {
        lines.dropFirst().reduce(into: lines.first?.styledText ?? AttributedString()) { result, line in
            result += AttributedString("\n") + line.styledText
        }
    }

    /// Makes a promo with a line for each line of text, leaving out blank ones. Only promo colors and weights are kept. Fails when nothing is left.
    public init?(id: UUID = UUID(), text: AttributedString) {
        let lines = text.characters.split(whereSeparator: \.isNewline).compactMap { line -> PromoLine? in
            guard let start = line.firstIndex(where: { !$0.isWhitespace }),
                  let last = line.lastIndex(where: { !$0.isWhitespace }) else { return nil }
            return PromoLine(text[start...last])
        }
        guard !lines.isEmpty else { return nil }
        self.id = id
        self.lines = lines
    }
}

extension [PromoMessage] {
    /// The promo that follows another one, going back to the first after the last. Also starts from the first when the other one is gone.
    public func next(after id: PromoMessage.ID?) -> PromoMessage? {
        guard let index = firstIndex(where: { $0.id == id }), index + 1 < count else { return first }
        return self[index + 1]
    }
}
