import StreamEvents

/// Adds a channel's messages to the live session, and takes them off the widget when they're removed on Twitch.
@MainActor
public final class TwitchPublisher {
    private struct Published {
        let userID: String?
        let eventID: StreamEvent.ID
    }

    private let events: EventManager
    private var sessionID: StreamSession.ID?
    private var published: [String: Published] = [:]
    private var giftBatches: Set<String> = []

    public init(events: EventManager) {
        self.events = events
    }

    public func handle(_ event: TwitchEvent) {
        switch event {
        case .posted(let post): publish(post)
        case .removed(let removal): remove(removal)
        }
    }

    private func publish(_ post: TwitchEvent.Post) {
        guard events.isLive else { return }
        if events.session?.id != sessionID {
            sessionID = events.session?.id
            published = [:]
            giftBatches = []
        }
        // Twitch can send the same message more than once
        guard published[post.id] == nil else { return }
        if let batch = post.giftBatch, !giftBatches.insert(batch).inserted { return }
        guard let event = try? events.add(post.message, source: .twitch, author: post.author, kind: post.kind, chat: post.chat) else { return }
        published[post.id] = Published(userID: post.userID, eventID: event.id)
    }

    private func remove(_ removal: TwitchEvent.Removal) {
        let removed = switch removal {
        case .message(let id): published[id].map { [$0] } ?? []
        case .user(let id): published.values.filter { $0.userID == id }
        case .everything: Array(published.values)
        }
        guard !removed.isEmpty else { return }
        events.hide(Set(removed.map(\.eventID)))
    }
}
