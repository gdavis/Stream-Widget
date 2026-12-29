import Foundation

/// What a service reports about an event beyond the text that's shown. It's only kept while the app is open.
public struct EventDetails: Equatable, Sendable {
    public var userID: String?
    /// How many bits, points, subs, viewers or months, or how much money. A first sub has none.
    public var amount: Decimal?
    /// The title of the channel point reward.
    public var reward: String?
    /// What the viewer wrote, without emotes.
    public var words: String?

    public init(userID: String? = nil, amount: Decimal? = nil, reward: String? = nil, words: String? = nil) {
        self.userID = userID
        self.amount = amount
        self.reward = reward
        self.words = words
    }
}
