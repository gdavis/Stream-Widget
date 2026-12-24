import Foundation

/// A promo for the widget's header, which shows its lines one at a time.
public struct PromoMessage: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public let lines: [String]

    public var text: String { lines.joined(separator: "\n") }

    /// Makes a promo with a line for each line of text, leaving out blank ones. Fails when nothing is left.
    public init?(id: UUID = UUID(), text: String) {
        let lines = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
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
