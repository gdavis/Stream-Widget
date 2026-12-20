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

    /// What an event is about, which decides where it's shown.
    public enum Category: String, Sendable, CaseIterable {
        case project, community
    }

    public enum Work: String, Sendable, CaseIterable {
        case feature, bug, refactor, design, test, docs, performance, setup
    }

    public enum Kind: String, Sendable {
        case milestone, task, chat, follow, subscription, giftedSubscription, raid, cheer
        case reward, powerUp, hypeTrain, charity, goal, poll, prediction
    }

    public enum Status: String, Sendable, CaseIterable {
        case active, completed, failed
    }

    public let id: UUID
    public let sessionID: UUID
    public let timestamp: Date
    public let source: Source
    /// The name shown for whoever caused the event, such as an approved agent or a Twitch user.
    public let author: String?
    /// The project's folder name, so viewers can tell projects apart, such as for an agent, a commit or a build.
    public let project: String?
    public let kind: Kind
    public let category: Category
    public internal(set) var work: Work?
    public let chat: ChatDetails?
    public internal(set) var message: String
    public internal(set) var status: Status?
    public internal(set) var finishedAt: Date?
    public internal(set) var isHidden: Bool

    public init(
        id: UUID = UUID(),
        sessionID: UUID,
        timestamp: Date = .now,
        source: Source,
        author: String? = nil,
        project: String? = nil,
        kind: Kind = .milestone,
        category: Category? = nil,
        work: Work? = nil,
        chat: ChatDetails? = nil,
        message: String,
        status: Status? = nil,
        finishedAt: Date? = nil,
        isHidden: Bool = false
    ) {
        self.id = id
        self.sessionID = sessionID
        self.timestamp = timestamp
        self.source = source
        self.author = author
        self.project = project
        self.kind = kind
        self.category = category ?? (source == .twitch ? .community : .project)
        self.work = work
        self.chat = chat
        self.message = message
        self.status = status
        self.finishedAt = finishedAt
        self.isHidden = isHidden
    }
}
