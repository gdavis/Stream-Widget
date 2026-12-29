import Foundation
import StreamEvents

public enum TwitchEvent: Equatable, Sendable {
    case posted(Post)
    case removed(Removal)

    public struct Post: Equatable, Sendable {
        public let id: String
        public let userID: String?
        /// The viewer it came from, or nothing for something about the whole channel.
        public let author: String?
        public let kind: StreamEvent.Kind
        public let message: String
        public var chat: ChatDetails?
        /// Shared by a batch of gifted subs and the separate notice Twitch sends for each gift in it.
        public var giftBatch: String?
        public var details = EventDetails()
    }

    public enum Removal: Equatable, Sendable {
        case message(String)
        case user(String)
        case everything
    }
}

extension TwitchEvent {
    init?(_ message: IRCMessage) {
        let tags = message.tags
        // during a shared chat, Twitch also sends what's posted in the other channels
        if let source = tags["source-room-id"], source != tags["room-id"] { return nil }
        switch message.command {
        case "PRIVMSG", "USERNOTICE":
            guard let post = Post(message) else { return nil }
            self = .posted(post)
        case "CLEARMSG":
            guard let id = tags["target-msg-id"] else { return nil }
            self = .removed(.message(id))
        case "CLEARCHAT":
            self = .removed(tags["target-user-id"].map(Removal.user) ?? .everything)
        default:
            return nil
        }
    }
}

extension TwitchEvent.Post {
    fileprivate init?(_ message: IRCMessage) {
        let tags = message.tags
        guard let id = tags["id"], let author = tags["display-name"] ?? tags["login"] ?? message.sender else { return nil }
        self.id = id
        self.author = author
        userID = tags["user-id"]
        let text = message.parameters.count > 1 ? Self.withoutAction(message.parameters[1]) : ""

        if message.command == "PRIVMSG" || tags["msg-id"] == "announcement" {
            guard let bits = tags["bits"].flatMap(Int.init) else {
                kind = .chat
                self.message = text
                chat = ChatDetails(tags: tags)
                return
            }
            kind = .cheer
            details.amount = Decimal(bits)
            details.words = Self.withoutCheers(Self.withoutEmotes(text, tags), totaling: bits)
            self.message = Self.joined("\(author) cheered \(bits) \(bits == 1 ? "bit" : "bits")", Self.withoutCheers(text, totaling: bits))
            return
        }

        guard let kind = tags["msg-id"].flatMap(StreamEvent.Kind.init(notice:)), let summary = Self.raid(tags) ?? tags["system-msg"] else { return nil }
        self.kind = kind
        self.message = Self.joined(summary, text)
        details.amount = Self.amount(tags)
        details.words = Self.withoutEmotes(text, tags)
        if kind == .giftedSubscription { giftBatch = tags["msg-param-community-gift-id"] }
    }

    /// Twitch's own wording for a raid doesn't start with who raided.
    private static func raid(_ tags: [String: String]) -> String? {
        guard tags["msg-id"] == "raid", let raider = tags["msg-param-displayName"], let viewers = tags["msg-param-viewerCount"] else { return nil }
        return "\(raider) has raided with \(viewers) \(viewers == "1" ? "viewer" : "viewers")!"
    }

    private static func amount(_ tags: [String: String]) -> Decimal? {
        switch tags["msg-id"] {
        case "resub": tags["msg-param-cumulative-months"].flatMap { Decimal(string: $0) }
        case "submysterygift": tags["msg-param-mass-gift-count"].flatMap { Decimal(string: $0) }
        case "subgift": 1
        case "raid": tags["msg-param-viewerCount"].flatMap { Decimal(string: $0) }
        default: nil
        }
    }

    private static func withoutEmotes(_ text: String, _ tags: [String: String]) -> String {
        ChatDetails(tags: tags).words(in: text)
    }

    /// Messages sent with `/me` arrive wrapped in a marker.
    private static func withoutAction(_ text: String) -> String {
        let prefix = "\u{1}ACTION "
        return text.hasPrefix(prefix) ? String(text.dropFirst(prefix.count).prefix { $0 != "\u{1}" }) : text
    }

    /// Leaves out words like `Cheer100`, but only when they account for all of the bits.
    private static func withoutCheers(_ text: String, totaling bits: Int) -> String {
        var total = 0
        let words = text.split(separator: " ").filter { word in
            let name = word.prefix { $0.isLetter }
            guard !name.isEmpty, let amount = Int(word.dropFirst(name.count)) else { return true }
            total += amount
            return false
        }
        return total == bits ? words.joined(separator: " ") : text
    }

    private static func joined(_ summary: String, _ note: String) -> String {
        note.isEmpty ? summary : "\(summary) “\(note)”"
    }
}

private extension StreamEvent.Kind {
    init?(notice: String) {
        switch notice {
        case "sub", "resub", "giftpaidupgrade", "anongiftpaidupgrade", "primepaidupgrade": self = .subscription
        case "subgift", "submysterygift": self = .giftedSubscription
        case "raid": self = .raid
        default: return nil
        }
    }
}

private extension ChatDetails {
    init(tags: [String: String]) {
        let badges = Set(tags["badges", default: ""].split(separator: ",").map { $0.prefix { $0 != "/" } })
        let role: Role? = if badges.contains("broadcaster") {
            .broadcaster
        } else if badges.contains("moderator") || badges.contains("lead_moderator") {
            .moderator
        } else if badges.contains("vip") {
            .vip
        } else if badges.contains("subscriber") || badges.contains("founder") {
            .subscriber
        } else {
            nil
        }
        self.init(
            color: tags["color"],
            role: role,
            badges: tags["badges", default: ""].split(separator: ",").map(String.init),
            emotes: Self.emotes(in: tags["emotes", default: ""]),
            isHighlighted: tags["msg-id"] == "highlighted-message"
        )
    }

    /// Reads a list such as `25:0-4,12-16/1902:6-10`.
    static func emotes(in list: String) -> [Emote] {
        list.split(separator: "/").flatMap { entry -> [Emote] in
            let parts = entry.split(separator: ":")
            guard parts.count == 2 else { return [] }
            return parts[1].split(separator: ",").compactMap { range in
                let bounds = range.split(separator: "-").compactMap { Int($0) }
                return bounds.count == 2 ? Emote(id: String(parts[0]), start: bounds[0], end: bounds[1]) : nil
            }
        }
    }
}
