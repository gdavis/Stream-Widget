import Foundation
import Observation

/// Owns the public feed. Every source adds and changes events here, and views only read the result.
@MainActor
@Observable
public final class EventManager {
    public private(set) var session: StreamSession?
    /// Every event in the current or most recent session, including hidden ones.
    public private(set) var events: [StreamEvent] = [] {
        didSet { feed = Array(events.filter { !$0.isHidden }.suffix(Self.feedLimit)) }
    }
    /// The newest visible events, as shown on stream.
    public private(set) var feed: [StreamEvent] = []
    static let feedLimit = 200

    public init() {}

    public func startSession() {
        guard session == nil else { return }
        events.removeAll()
        session = StreamSession()
    }

    public func endSession() {
        session = nil
    }

    @discardableResult
    public func add(
        _ message: String,
        source: StreamEvent.Source,
        author: String? = nil,
        kind: StreamEvent.Kind = .milestone,
        status: StreamEvent.Status? = nil
    ) throws -> StreamEvent {
        guard let session else { throw EventError.noSession }
        let event = StreamEvent(
            sessionID: session.id, source: source, author: author, kind: kind, message: message, status: status
        )
        events.append(event)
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
        return event
    }

    public func setHidden(_ isHidden: Bool, for id: StreamEvent.ID) {
        guard let index = events.firstIndex(where: { $0.id == id }) else { return }
        events[index].isHidden = isHidden
    }

    /// Hides everything currently in the feed without removing it from the session.
    public func clearFeed() {
        events = events.map { event in
            var event = event
            event.isHidden = true
            return event
        }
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
