import CoreData
import StreamEvents

@objc(SessionRecord)
final class SessionRecord: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var startedAt: Date
    @NSManaged var endedAt: Date?
    @NSManaged var events: Set<EventRecord>

    var session: StreamSession { StreamSession(id: id, startedAt: startedAt, endedAt: endedAt) }

    func update(from session: StreamSession) {
        id = session.id
        startedAt = session.startedAt
        endedAt = session.endedAt
    }
}

@objc(EventRecord)
final class EventRecord: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var timestamp: Date
    @NSManaged var source: String
    @NSManaged var author: String?
    @NSManaged var project: String?
    @NSManaged var kind: String
    @NSManaged var category: String?
    @NSManaged var work: String?
    @NSManaged var chat: Data?
    @NSManaged var message: String
    @NSManaged var status: String?
    @NSManaged var finishedAt: Date?
    @NSManaged var isHidden: Bool
    @NSManaged var session: SessionRecord

    var event: StreamEvent? {
        guard let source = StreamEvent.Source(rawValue: source), let kind = StreamEvent.Kind(rawValue: kind) else { return nil }
        return StreamEvent(
            id: id, sessionID: session.id, timestamp: timestamp, source: source, author: author, project: project, kind: kind,
            category: category.flatMap(StreamEvent.Category.init), work: work.flatMap(StreamEvent.Work.init),
            chat: chat.flatMap { try? JSONDecoder().decode(ChatDetails.self, from: $0) }, message: message,
            status: status.flatMap(StreamEvent.Status.init), finishedAt: finishedAt, isHidden: isHidden
        )
    }

    func update(from event: StreamEvent) {
        id = event.id
        timestamp = event.timestamp
        source = event.source.rawValue
        author = event.author
        project = event.project
        kind = event.kind.rawValue
        category = event.category.rawValue
        work = event.work?.rawValue
        chat = event.chat.flatMap { try? JSONEncoder().encode($0) }
        message = event.message
        status = event.status?.rawValue
        finishedAt = event.finishedAt
        isHidden = event.isHidden
    }
}
