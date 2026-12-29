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
    /// Whether the promo gets a turn. One that's off stays saved.
    public var isOn: Bool
    public let lines: [PromoLine]

    /// The whole promo with its styles, for editing.
    public var text: AttributedString {
        lines.dropFirst().reduce(into: lines.first?.styledText ?? AttributedString()) { result, line in
            result += AttributedString("\n") + line.styledText
        }
    }

    /// Makes a promo with a line for each line of text, leaving out blank ones. Only promo colors and weights are kept. Fails when nothing is left.
    public init?(id: UUID = UUID(), isOn: Bool = true, text: AttributedString) {
        let lines = text.characters.split(whereSeparator: \.isNewline).compactMap { line -> PromoLine? in
            guard let start = line.firstIndex(where: { !$0.isWhitespace }),
                  let last = line.lastIndex(where: { !$0.isWhitespace }) else { return nil }
            return PromoLine(text[start...last])
        }
        guard !lines.isEmpty else { return nil }
        self.id = id
        self.isOn = isOn
        self.lines = lines
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        // missing from promos that were saved before they could be turned off
        isOn = try values.decodeIfPresent(Bool.self, forKey: .isOn) ?? true
        lines = try values.decode([PromoLine].self, forKey: .lines)
    }
}

extension [PromoMessage] {
    /// The promo that follows another one, going back to the first after the last and skipping any that are off. Also starts from the first when the other one is gone.
    public func next(after id: PromoMessage.ID?) -> PromoMessage? {
        let start = firstIndex { $0.id == id }.map { $0 + 1 } ?? 0
        return (self[start...] + self[..<start]).first(where: \.isOn)
    }
}
