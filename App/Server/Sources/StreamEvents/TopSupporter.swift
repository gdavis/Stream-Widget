import Foundation

/// The viewer the widget's header thanks.
public struct TopSupporter: Hashable, Sendable {
    public enum Title: Hashable, Sendable {
        case gifter, donator, subscriber

        public var label: String {
            switch self {
            case .gifter: "Top gifter"
            case .donator: "Top donator"
            case .subscriber: "Latest sub"
            }
        }
    }

    /// What a sub is worth, in cents.
    static let subCents = 600

    public let title: Title
    public let name: String
    /// How many subs the top gifter has given away in all.
    public let giftCount: Int?
    /// How much the top donator has given in all, in cents.
    public let donatedCents: Int?

    /// Picks from the visible events. The top gifter and the top donator compete by the money they gave, and when it's level the one who gave most recently wins. With neither, it's the latest subscriber.
    public init?(events: [StreamEvent]) {
        var gifts = Tally()
        var donations = Tally()
        var latestSubscriber: String?
        for (position, event) in events.enumerated() where !event.isHidden {
            guard let name = event.author else { continue }
            switch event.kind {
            case .giftedSubscription:
                gifts.add(event.giftedSubCount * Self.subCents, count: event.giftedSubCount, for: name, at: position)
            case .cheer:
                donations.add(event.amount(after: "cheered").flatMap { Int(exactly: $0) } ?? 0, for: name, at: position)
            case .charity:
                donations.add(event.amount(after: "donated").flatMap { Int(exactly: ($0 * 100).rounded()) } ?? 0, for: name, at: position)
            case .subscription:
                latestSubscriber = name
            default:
                break
            }
        }

        switch (gifts.leader, donations.leader) {
        case let (gifter?, donator?):
            let gifterWins = (gifter.cents, gifter.updatedAt) > (donator.cents, donator.updatedAt)
            if gifterWins {
                self.init(title: .gifter, name: gifter.name, giftCount: gifter.count)
            } else {
                self.init(title: .donator, name: donator.name, donatedCents: donator.cents)
            }
        case let (gifter?, nil):
            self.init(title: .gifter, name: gifter.name, giftCount: gifter.count)
        case let (nil, donator?):
            self.init(title: .donator, name: donator.name, donatedCents: donator.cents)
        case (nil, nil):
            guard let latestSubscriber else { return nil }
            self.init(title: .subscriber, name: latestSubscriber)
        }
    }

    public init(title: Title, name: String, giftCount: Int? = nil, donatedCents: Int? = nil) {
        self.title = title
        self.name = name
        self.giftCount = giftCount
        self.donatedCents = donatedCents
    }
}

/// What each viewer has given so far, in cents and in gifts, and where in the session they last gave.
private struct Tally {
    private struct Total {
        var cents = 0
        var count = 0
        var updatedAt = 0
    }

    private var totals: [String: Total] = [:]

    var leader: (name: String, cents: Int, count: Int, updatedAt: Int)? {
        totals.max { ($0.value.cents, $0.value.updatedAt) < ($1.value.cents, $1.value.updatedAt) }
            .map { ($0.key, $0.value.cents, $0.value.count, $0.value.updatedAt) }
    }

    mutating func add(_ cents: Int, count: Int = 1, for name: String, at position: Int) {
        guard cents > 0 else { return }
        var total = totals[name] ?? Total()
        total.cents += cents
        total.count += count
        total.updatedAt = position
        totals[name] = total
    }
}

extension StreamEvent {
    /// The number that follows a word in the message, such as the bits in "cheered 100 bits" or the dollars in "donated $5.00".
    fileprivate func amount(after word: Substring) -> Double? {
        let words = message.split(separator: " ")
        guard let index = words.firstIndex(of: word), words.indices.contains(index + 1) else { return nil }
        return Double(words[index + 1].filter { $0.isNumber || $0 == "." })
    }

    /// How many subs a gifted sub event gave away. Twitch words a batch as "is gifting 5 Tier 1 Subs to the community", and a single gift has no count.
    public var giftedSubCount: Int {
        max(amount(after: "gifting").flatMap { Int(exactly: $0) } ?? 1, 1)
    }
}
