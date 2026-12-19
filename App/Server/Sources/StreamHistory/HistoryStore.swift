import CoreData
import Observation
import StreamEvents

@MainActor
@Observable
public final class HistoryStore: EventStore {
    /// Finished sessions, newest first.
    public private(set) var pastSessions: [StreamSession] = []
    @ObservationIgnored let container: NSPersistentContainer
    private var context: NSManagedObjectContext { container.viewContext }

    static let modelURL = Bundle.module.url(forResource: "History", withExtension: "momd")
    private static let model = modelURL.flatMap(NSManagedObjectModel.init(contentsOf:))

    public init(url: URL) throws {
        guard let model = Self.model else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        container = NSPersistentContainer(name: "History", managedObjectModel: model)
        container.persistentStoreDescriptions = [NSPersistentStoreDescription(url: url)]
        var failure: Error?
        container.loadPersistentStores { _, error in failure = error }
        if let failure { throw failure }
        try closeInterruptedSessions()
        try reload()
    }

    public func save(_ session: StreamSession) throws {
        try commit {
            let record = try sessionRecord(session.id) ?? SessionRecord(context: context)
            record.update(from: session)
        }
        try reload()
    }

    public func save(_ events: [StreamEvent]) throws {
        try commit {
            let request = NSFetchRequest<EventRecord>(entityName: "EventRecord")
            request.predicate = NSPredicate(format: "id IN %@", events.map(\.id))
            let existing = Dictionary(try context.fetch(request).map { ($0.id, $0) }) { first, _ in first }
            for event in events {
                if let record = existing[event.id] {
                    record.update(from: event)
                } else {
                    guard let session = try sessionRecord(event.sessionID) else { throw HistoryError.missingSession }
                    let record = EventRecord(context: context)
                    record.update(from: event)
                    record.session = session
                }
            }
        }
    }

    /// A session's events in the order they were shown, with finished tasks at the time they finished.
    public func events(in sessionID: StreamSession.ID) throws -> [StreamEvent] {
        let request = NSFetchRequest<EventRecord>(entityName: "EventRecord")
        request.predicate = NSPredicate(format: "session.id == %@", sessionID as NSUUID)
        request.sortDescriptors = [NSSortDescriptor(key: "timestamp", ascending: true)]
        return try context.fetch(request).compactMap(\.event).sorted { $0.finishedAt ?? $0.timestamp < $1.finishedAt ?? $1.timestamp }
    }

    public func expiredSessionCount(for retention: HistoryRetention, now: Date = .now) throws -> Int {
        guard let request = expiredSessions(for: retention, now: now) else { return 0 }
        return try context.count(for: request)
    }

    public func deleteExpiredSessions(for retention: HistoryRetention, now: Date = .now) throws {
        guard let request = expiredSessions(for: retention, now: now) else { return }
        try commit { try context.fetch(request).forEach(context.delete) }
        try reload()
    }

    private func expiredSessions(for retention: HistoryRetention, now: Date) -> NSFetchRequest<SessionRecord>? {
        guard let cutoff = retention.cutoff(from: now) else { return nil }
        let request = NSFetchRequest<SessionRecord>(entityName: "SessionRecord")
        request.predicate = NSPredicate(format: "endedAt != nil AND endedAt < %@", cutoff as NSDate)
        return request
    }

    // NOTE: A crash leaves a session without an end date, which would keep it forever. Its last event is the closest known end. Its tasks are over too.
    private func closeInterruptedSessions() throws {
        let request = NSFetchRequest<SessionRecord>(entityName: "SessionRecord")
        request.predicate = NSPredicate(format: "endedAt == nil")
        try commit {
            for record in try context.fetch(request) {
                record.endedAt = record.events.map { $0.finishedAt ?? $0.timestamp }.max() ?? record.startedAt
                for event in record.events where event.status == StreamEvent.Status.active.rawValue { event.status = nil }
            }
        }
    }

    private func sessionRecord(_ id: UUID) throws -> SessionRecord? {
        let request = NSFetchRequest<SessionRecord>(entityName: "SessionRecord")
        request.predicate = NSPredicate(format: "id == %@", id as NSUUID)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    private func reload() throws {
        let request = NSFetchRequest<SessionRecord>(entityName: "SessionRecord")
        request.predicate = NSPredicate(format: "endedAt != nil")
        request.sortDescriptors = [NSSortDescriptor(key: "startedAt", ascending: false)]
        pastSessions = try context.fetch(request).map(\.session)
    }

    private func commit(_ changes: () throws -> Void) throws {
        do {
            try changes()
            if context.hasChanges { try context.save() }
        } catch {
            context.rollback()
            throw error
        }
    }
}

enum HistoryError: LocalizedError {
    case missingSession

    var errorDescription: String? { "The event’s session isn’t in history." }
}
