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
            let top = TopSupporter(events: events)
            if top != topSupporter { topSupporter = top }
        }
    }
    /// The viewer to thank in the header, picked from the visible events of the current or most recent session.
    public private(set) var topSupporter: TopSupporter?
    /// The newest visible events, as shown on stream. Each category has its own limit, so a busy one can't push out another.
    public private(set) var feed: [StreamEvent] = []
    /// Why part of the current or most recent session couldn’t be saved. Publishing continues regardless.
    public private(set) var storageError: String?
    static let feedLimit = 200
    /// Called once for every event that's added, and never for later changes to it.
    @ObservationIgnored public var onAdd: (@MainActor (StreamEvent) -> Void)?
    /// Called with the events that were taken off the feed, by the streamer or because a service removed them.
    @ObservationIgnored public var onHide: (@MainActor (Set<StreamEvent.ID>) -> Void)?
    @ObservationIgnored private let store: (any EventStore)?
    /// Events whose text the streamer changed, which keeps it as it is.
    @ObservationIgnored private var edited: Set<StreamEvent.ID> = []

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
        edited.removeAll()
        storageError = nil
        let new = StreamSession(isSimulated: isSimulated)
        session = new
        persist { try $0.save(new) }
    }

    public func endSession() {
        guard var ended = session else { return }
        stopTasks { _ in true }
        session = nil
        if ended.isSimulated {
            events.removeAll()
            return
        }
        ended.endedAt = .now
        persist { try $0.save(ended) }
    }

    /// Adds an agent's milestone, or a task it will report on. Agents can't publish into a test.
    public func publish(
        _ message: String, work: StreamEvent.Work? = nil, project: String? = nil, isTask: Bool = false, from agent: String
    ) throws -> StreamEvent {
        guard isLive else { throw EventError.noSession }
        return try add(
            message, source: .agent, author: agent, project: project, kind: isTask ? .task : .milestone, work: work,
            status: isTask ? .active : nil
        )
    }

    /// Changes one of an agent's own tasks. A task that was abandoned becomes active again unless it's finished.
    public func updateTask(
        _ id: StreamEvent.ID, message: String? = nil, status: StreamEvent.Status? = nil, from agent: String
    ) throws -> StreamEvent {
        guard isLive else { throw EventError.noSession }
        guard let task = events.first(where: { $0.id == id }), task.kind == .task, task.source == .agent, task.author == agent else {
            throw EventError.unknownEvent
        }
        return try update(id, message: message, status: status ?? task.status ?? .active)
    }

    /// Stops showing tasks as in progress, for when their agent is gone.
    public func abandon(_ ids: Set<StreamEvent.ID>) {
        stopTasks { ids.contains($0.id) }
    }

    private func stopTasks(where matches: (StreamEvent) -> Bool) {
        change { $0.status == .active && matches($0) } to: { $0.status = nil }
    }

    @discardableResult
    public func add(
        _ message: String,
        source: StreamEvent.Source,
        author: String? = nil,
        project: String? = nil,
        kind: StreamEvent.Kind = .milestone,
        work: StreamEvent.Work? = nil,
        chat: ChatDetails? = nil,
        details: EventDetails = EventDetails(),
        status: StreamEvent.Status? = nil
    ) throws -> StreamEvent {
        guard let session else { throw EventError.noSession }
        let event = StreamEvent(
            sessionID: session.id, source: source, author: author, project: project, kind: kind, work: work, chat: chat,
            details: details, message: message, status: status
        )
        events.append(event)
        persist { try $0.save([event]) }
        onAdd?(event)
        return event
    }

    /// Whether the streamer can change an event's text. Viewers' messages stay as they wrote them.
    public func canEdit(_ id: StreamEvent.ID) -> Bool {
        session != nil && events.contains { $0.id == id && $0.category == .project && !$0.isHidden }
    }

    /// Changes an event for the streamer. Updates from its source can't replace the new text.
    public func edit(_ id: StreamEvent.ID, message: String, work: StreamEvent.Work?) {
        guard canEdit(id) else { return }
        change { $0.id == id && ($0.message != message || $0.work != work) } to: { event in
            if event.message != message { edited.insert(id) }
            event.message = message
            event.work = work
        }
    }

    /// Changes an event in place, except for text the streamer edited. It keeps its position in the feed until it finishes, which makes it the newest. A hidden event stays hidden.
    @discardableResult
    public func update(
        _ id: StreamEvent.ID,
        message: String? = nil,
        status: StreamEvent.Status? = nil
    ) throws -> StreamEvent {
        guard session != nil else { throw EventError.noSession }
        guard let index = events.firstIndex(where: { $0.id == id }) else { throw EventError.unknownEvent }
        var event = events[index]
        let finishes = status == .completed || status == .failed
        let isNewResult = finishes && status != event.status
        if let message, !edited.contains(id) { event.message = message }
        if let status { event.status = status }
        if status == .active { event.finishedAt = nil }
        if isNewResult {
            event.finishedAt = .now
            events = events.filter { $0.id != id } + [event]
        } else {
            events[index] = event
        }
        persist { try $0.save([event]) }
        return event
    }

    /// Takes events off the feed. They stay in the session, marked as hidden.
    public func hide(_ ids: Set<StreamEvent.ID>) {
        let visible = Set(events.filter { ids.contains($0.id) && !$0.isHidden }.map(\.id))
        guard !visible.isEmpty else { return }
        change { visible.contains($0.id) } to: { $0.isHidden = true }
        onHide?(visible)
    }

    private func change(where matches: (StreamEvent) -> Bool, to edit: (inout StreamEvent) -> Void) {
        var changed: [StreamEvent] = []
        let updated = events.map { event in
            guard matches(event) else { return event }
            var event = event
            edit(&event)
            changed.append(event)
            return event
        }
        guard !changed.isEmpty else { return }
        events = updated
        persist { try $0.save(changed) }
    }

    /// Hides every event in a category, or in all of them when none is given.
    public func clearFeed(_ category: StreamEvent.Category? = nil) {
        hide(Set(events.filter { category == nil || $0.category == category }.map(\.id)))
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
            "No stream session is running, so nothing was published. Don’t retry. Try again when you begin your next task."
        case .unknownEvent:
            "That event isn’t part of the current session, so nothing was changed."
        }
    }
}
