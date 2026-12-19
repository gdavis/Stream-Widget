import Foundation
import Observation

@MainActor
public protocol EventStore {
    func save(_ session: StreamSession) throws
    func save(_ events: [StreamEvent]) throws
}

/// Owns the public feed. Every source adds and changes events here, and views only read the result.
@MainActor
@Observable
public final class EventManager {
    public private(set) var session: StreamSession?
    /// Every event in the current or most recent session, including hidden ones.
    public private(set) var events: [StreamEvent] = [] {
        didSet {
            var counts: [StreamEvent.Category: Int] = [:]
            feed = events.reversed().filter { event in
                guard !event.isHidden else { return false }
                counts[event.category, default: 0] += 1
                return counts[event.category, default: 0] <= Self.feedLimit
            }.reversed()
        }
    }
    /// The newest visible events, as shown on stream. Each category has its own limit, so a busy one can't push out another.
    public private(set) var feed: [StreamEvent] = []
    /// Why part of the current or most recent session couldn’t be saved. Publishing continues regardless.
    public private(set) var storageError: String?
    static let feedLimit = 200
    @ObservationIgnored private let store: (any EventStore)?

    public init(store: (any EventStore)? = nil) {
        self.store = store
    }

    public var isLive: Bool { session?.isSimulated == false }
    public var isTesting: Bool { session?.isSimulated == true }

    /// Starting a real session ends a running test. Otherwise the running session continues.
    public func startSession(isSimulated: Bool = false) {
        if isTesting, !isSimulated { endSession() }
        guard session == nil else { return }
        events.removeAll()
        storageError = nil
        let new = StreamSession(isSimulated: isSimulated)
        session = new
        persist { try $0.save(new) }
    }

    public func endSession() {
        guard var ended = session else { return }
        session = nil
        if ended.isSimulated {
            events.removeAll()
            return
        }
        ended.endedAt = .now
        persist { try $0.save(ended) }
    }

    /// Adds an agent's milestone. Agents can't publish into a test.
    public func publish(_ message: String, work: StreamEvent.Work? = nil, from agent: String) throws -> StreamEvent {
        guard isLive else { throw EventError.noSession }
        return try add(message, source: .agent, author: agent, work: work)
    }

    @discardableResult
    public func add(
        _ message: String,
        source: StreamEvent.Source,
        author: String? = nil,
        kind: StreamEvent.Kind = .milestone,
        work: StreamEvent.Work? = nil,
        chat: ChatDetails? = nil,
        status: StreamEvent.Status? = nil
    ) throws -> StreamEvent {
        guard let session else { throw EventError.noSession }
        let event = StreamEvent(
            sessionID: session.id, source: source, author: author, kind: kind, work: work, chat: chat, message: message, status: status
        )
        events.append(event)
        persist { try $0.save([event]) }
        return event
    }

    /// Changes an event in place. It keeps its position in the feed, and a hidden event stays hidden.
    @discardableResult
    public func update(
        _ id: StreamEvent.ID,
        message: String? = nil,
        status: StreamEvent.Status? = nil
    ) throws -> StreamEvent {
        guard session != nil else { throw EventError.noSession }
        guard let index = events.firstIndex(where: { $0.id == id }) else { throw EventError.unknownEvent }
        var event = events[index]
        if let message { event.message = message }
        if let status { event.status = status }
        events[index] = event
        persist { try $0.save([event]) }
        return event
    }

    /// Takes events off the feed. They stay in the session, marked as hidden.
    public func hide(_ ids: Set<StreamEvent.ID>) {
        var changed: [StreamEvent] = []
        events = events.map { event in
            guard ids.contains(event.id), !event.isHidden else { return event }
            var event = event
            event.isHidden = true
            changed.append(event)
            return event
        }
        persist { try $0.save(changed) }
    }

    public func clearFeed() {
        hide(Set(events.map(\.id)))
    }

    private func persist(_ save: (any EventStore) throws -> Void) {
        guard let store, !isTesting else { return }
        do { try save(store) }
        catch { storageError = error.localizedDescription }
    }
}

public enum EventError: LocalizedError {
    case noSession
    case unknownEvent

    public var errorDescription: String? {
        switch self {
        case .noSession:
            "No stream session is running, so nothing was published. Don’t retry until the user starts a session."
        case .unknownEvent:
            "That event isn’t part of the current session, so nothing was changed."
        }
    }
}
