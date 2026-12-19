import Foundation

public struct StreamSession: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let startedAt = Date.now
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

    public let id = UUID()
    public let sessionID: UUID
    public let timestamp = Date.now
    public let source: Source
    /// The name shown for whoever caused the event, such as an approved agent or a Twitch user.
    public let author: String?
    public let kind: Kind
    public internal(set) var message: String
    public internal(set) var status: Status?
    public internal(set) var isHidden = false
}
