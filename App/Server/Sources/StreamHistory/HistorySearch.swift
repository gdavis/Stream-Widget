import CoreData
import StreamEvents

/// The messages in one session that match a search, newest first.
public struct SessionMatches: Identifiable, Equatable, Sendable {
    public let session: StreamSession
    public internal(set) var events: [StreamEvent]

    public var id: StreamSession.ID { session.id }
}

extension HistoryStore {
    /// Finds saved messages whose text or sender contains every word, ignoring case and accents. The newest sessions come first.
    /// - Parameter limit: The most messages to return across all sessions.
    public func search(_ text: String, in category: StreamEvent.Category? = nil, limit: Int) async throws -> [SessionMatches] {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return [] }
        return try await container.performBackgroundTask { @Sendable context in
            let request = NSFetchRequest<EventRecord>(entityName: "EventRecord")
            var conditions = words.map { NSPredicate(format: "message CONTAINS[cd] %@ OR author CONTAINS[cd] %@", $0, $0) }
            if let category { conditions.append(Self.predicate(for: category)) }
            request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: conditions)
            request.sortDescriptors = [
                NSSortDescriptor(key: "session.startedAt", ascending: false),
                NSSortDescriptor(key: "timestamp", ascending: false)
            ]
            request.fetchLimit = limit
            request.relationshipKeyPathsForPrefetching = ["session"]
            return try context.fetch(request).reduce(into: []) { matches, record in
                guard let event = record.event else { return }
                if matches.last?.id == event.sessionID {
                    matches[matches.count - 1].events.append(event)
                } else {
                    matches.append(SessionMatches(session: record.session.session, events: [event]))
                }
            }
        }
    }

    // history from before categories were saved only has each message's source
    private nonisolated static func predicate(for category: StreamEvent.Category) -> NSPredicate {
        switch category {
        case .community: NSPredicate(format: "category == %@ OR (category == nil AND source == 'twitch')", category.rawValue)
        case .project: NSPredicate(format: "category == %@ OR (category == nil AND source != 'twitch')", category.rawValue)
        }
    }
}
