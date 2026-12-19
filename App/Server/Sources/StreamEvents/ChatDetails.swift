/// How Twitch shows a viewer and their message.
public struct ChatDetails: Codable, Equatable, Sendable {
    public enum Role: String, Codable, Sendable {
        case broadcaster, moderator, vip, subscriber
    }

    public struct Emote: Codable, Equatable, Sendable {
        public let id: String
        /// The first and last positions of the emote's name in the message, counted in Unicode scalars.
        public let start: Int
        public let end: Int

        public init(id: String, start: Int, end: Int) {
            self.id = id
            self.start = start
            self.end = end
        }
    }

    public enum Fragment: Equatable, Sendable {
        case text(String)
        case emote(id: String, name: String)
    }

    /// The viewer's name color as `#RRGGBB`, if they chose one.
    public let color: String?
    public let role: Role?
    public let emotes: [Emote]

    public init(color: String? = nil, role: Role? = nil, emotes: [Emote] = []) {
        self.color = color
        self.role = role
        self.emotes = emotes
    }

    /// Splits a message into text and emotes, in order. Emotes that don't fit the message stay as text.
    public func fragments(of message: String) -> [Fragment] {
        let scalars = Array(message.unicodeScalars)
        var fragments: [Fragment] = []
        var position = 0

        func text(_ range: Range<Int>) -> String {
            var view = String.UnicodeScalarView()
            view.append(contentsOf: scalars[range])
            return String(view)
        }

        for emote in emotes.sorted(by: { $0.start < $1.start })
        where emote.start >= position && emote.end >= emote.start && emote.end < scalars.count {
            if emote.start > position { fragments.append(.text(text(position..<emote.start))) }
            fragments.append(.emote(id: emote.id, name: text(emote.start..<emote.end + 1)))
            position = emote.end + 1
        }
        if position < scalars.count { fragments.append(.text(text(position..<scalars.count))) }
        return fragments
    }
}
