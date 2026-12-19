import Foundation

public struct StreamSession: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let startedAt: Date
    public internal(set) var endedAt: Date?
    /// Whether this is a test that only shows sample events and is never saved.
    public let isSimulated: Bool

    public init(id: UUID = UUID(), startedAt: Date = .now, endedAt: Date? = nil, isSimulated: Bool = false) {
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.isSimulated = isSimulated
    }
}

public struct StreamEvent: Identifiable, Equatable, Sendable {
    public enum Source: String, Sendable {
        case agent, manual, build, git, twitch
    }

    public enum Kind: String, Sendable {
        case milestone, task, follow, subscription, giftedSubscription, raid, cheer
    }

    public enum Status: String, Sendable {
        case active, completed, failed
    }

    public let id: UUID
    public let sessionID: UUID
    public let timestamp: Date
    public let source: Source
    /// The name shown for whoever caused the event, such as an approved agent or a Twitch user.
    public let author: String?
    public let kind: Kind
    public internal(set) var message: String
    public internal(set) var status: Status?
    public internal(set) var isHidden: Bool

    public init(
        id: UUID = UUID(),
        sessionID: UUID,
        timestamp: Date = .now,
        source: Source,
        author: String? = nil,
        kind: Kind = .milestone,
        message: String,
        status: Status? = nil,
        isHidden: Bool = false
    ) {
        self.id = id
        self.sessionID = sessionID
        self.timestamp = timestamp
        self.source = source
        self.author = author
        self.kind = kind
        self.message = message
        self.status = status
        self.isHidden = isHidden
    }
}
