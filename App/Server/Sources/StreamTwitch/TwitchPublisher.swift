import Foundation
import StreamEvents

/// Adds a channel's messages to the live session, and takes them off the widget when they're removed on Twitch.
@MainActor
public final class TwitchPublisher {
    private struct FollowGroup {
        let event: StreamEvent
        let firstFollower: String
        var others = 0
    }

    private struct Published {
        let userID: String?
        let eventID: StreamEvent.ID
    }

    private let events: EventManager
    private var sessionID: StreamSession.ID?
    private let followWindow: TimeInterval
    private var seen: Set<String> = []
    private var published: [String: Published] = [:]
    private var follows: FollowGroup?
    private var giftBatches: Set<String> = []

    /// - Parameter followWindow: How many seconds after a follow that others join its entry instead of adding their own.
    public init(events: EventManager, followWindow: TimeInterval = 30) {
        self.events = events
        self.followWindow = followWindow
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
            seen = []
            published = [:]
            giftBatches = []
            follows = nil
        }
        // Twitch can send the same message more than once
        guard seen.insert(post.id).inserted else { return }
        if let batch = post.giftBatch, !giftBatches.insert(batch).inserted { return }
        if post.kind == .follow, joinFollows() { return }
        var details = post.details
        details.userID = post.userID
        guard let event = try? events.add(
            post.message, source: .twitch, author: post.author, kind: post.kind, chat: post.chat, details: details
        ) else { return }
        published[post.id] = Published(userID: post.userID, eventID: event.id)
        if post.kind == .follow, let follower = post.author { follows = FollowGroup(event: event, firstFollower: follower) }
    }

    /// Adds a follow to the latest follow's entry, unless that entry is too old or was removed.
    private func joinFollows() -> Bool {
        guard var group = follows, Date.now.timeIntervalSince(group.event.timestamp) < followWindow,
              events.events.last(where: { $0.id == group.event.id })?.isHidden == false else { return false }
        group.others += 1
        follows = group
        let others = "\(group.others) \(group.others == 1 ? "other" : "others")"
        _ = try? events.update(group.event.id, message: "\(group.firstFollower) and \(others) are now following!")
        return true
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
