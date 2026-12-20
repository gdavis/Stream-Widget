import CoreData
import Foundation
import StreamEvents
@testable import StreamHistory
import Testing

@MainActor
final class HistoryStoreTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let day: TimeInterval = 86_400

    deinit { try? FileManager.default.removeItem(at: folder) }

    private func open() throws -> HistoryStore {
        try HistoryStore(url: folder.appending(path: "History.sqlite"))
    }

    private func addSession(to store: HistoryStore, endedDaysAgo days: Double?, lasting length: TimeInterval = 3_600) throws -> StreamSession {
        let end = days.map { Date.now.addingTimeInterval(-$0 * day) }
        let session = StreamSession(startedAt: (end ?? .now).addingTimeInterval(-length), endedAt: end)
        try store.save(session)
        try store.save([StreamEvent(sessionID: session.id, timestamp: session.startedAt, source: .agent, message: "Event")])
        return session
    }

    @Test func eventsSurviveARelaunchUnchanged() throws {
        let manager = EventManager(store: try open())
        manager.startSession()
        let id = try #require(manager.session?.id)
        let task = try manager.add("Building", source: .build, author: "claude", project: "Stream-Widget", kind: .task, status: .active)
        let mine = try manager.add("Fixing a private name", source: .manual, work: .bug)
        manager.edit(mine.id, message: "Fixing the restore button", work: .design)
        let chat = ChatDetails(color: "#1E90FF", role: .vip, badges: ["vip/1"], emotes: [.init(id: "25", start: 0, end: 4)], isHighlighted: true)
        try manager.add("Kappa", source: .twitch, author: "viewer", kind: .chat, chat: chat)
        try manager.update(task.id, message: "Built", status: .completed)
        manager.endSession()

        let store = try open()
        #expect(store.pastSessions.map(\.id) == [id])
        #expect(try store.events(in: id) == manager.events)
        #expect(manager.storageError == nil)
    }

    @Test(arguments: ["History", "History 2", "History 3", "History 4"])
    func historyFromEarlierVersionsStillOpens(version: String) async throws {
        let models = try #require(HistoryStore.modelURL)
        let model = try #require(NSManagedObjectModel(contentsOf: models.appending(path: "\(version).mom")))
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = try coordinator.addPersistentStore(type: .sqlite, at: folder.appending(path: "History.sqlite"))
        let context = NSManagedObjectContext(.mainQueue)
        context.persistentStoreCoordinator = coordinator
        let id = UUID()
        let session = NSEntityDescription.insertNewObject(forEntityName: "SessionRecord", into: context)
        session.setValuesForKeys(["id": id, "startedAt": Date.now, "endedAt": Date.now])
        for source in ["agent", "twitch"] {
            let event = NSEntityDescription.insertNewObject(forEntityName: "EventRecord", into: context)
            event.setValuesForKeys(["id": UUID(), "timestamp": Date.now, "source": source, "kind": "milestone", "message": source, "session": session])
        }
        try context.save()
        try coordinator.remove(file)

        let store = try open()
        let events = try store.events(in: id)
        #expect(events.map(\.message) == ["agent", "twitch"])
        #expect(events.map(\.category) == [.project, .community])
        #expect(events.map(\.work) == [nil, nil])
        for (category, source) in [(StreamEvent.Category.project, "agent"), (.community, "twitch")] {
            #expect(try await store.search(source, in: category, limit: 10).count == 1)
            #expect(try await store.search("t", in: category, limit: 10).flatMap(\.events).map(\.message) == [source])
        }
    }

    @Test func aCrashStopsTheTasksItInterrupted() throws {
        let manager = EventManager(store: try open())
        manager.startSession()
        let id = try #require(manager.session?.id)
        _ = try manager.publish("Building", isTask: true, from: "claude")
        #expect(try open().events(in: id).map(\.status) == [nil])
    }

    private func sessionWithMessages(in store: HistoryStore) throws -> EventManager {
        let manager = EventManager(store: store)
        manager.startSession()
        try manager.add("Fixing the restore button", source: .agent, author: "claude", work: .bug)
        try manager.add("does Restore work offline?", source: .twitch, author: "PixelPilot", kind: .chat)
        try manager.add("100% café time", source: .twitch, author: "mossy_dev", kind: .chat)
        return manager
    }

    @Test(arguments: [
        ("restore", ["does Restore work offline?", "Fixing the restore button"]),
        ("button FIXING", ["Fixing the restore button"]),
        ("pixelpilot offline", ["does Restore work offline?"]),
        ("CAFE", ["100% café time"]),
        ("0%", ["100% café time"]),
        ("restore café", []), ("rest*", []), ("  ", [])
    ])
    func searchFindsEveryWordInTheTextOrSender(text: String, expected: [String]) async throws {
        let store = try open()
        _ = try sessionWithMessages(in: store)
        #expect(try await store.search(text, limit: 10).flatMap(\.events).map(\.message) == expected)
    }

    @Test func searchCoversEverySessionNewestFirst() async throws {
        let store = try open()
        let older = try addSession(to: store, endedDaysAgo: 3)
        let newer = try addSession(to: store, endedDaysAgo: 1)
        let manager = EventManager(store: store)
        manager.startSession()
        let removed = try manager.add("Another event", source: .manual)
        manager.hide([removed.id])

        let matches = try await store.search("event", limit: 10)
        #expect(matches.map(\.id) == [manager.session?.id, newer.id, older.id])
        #expect(matches.first?.events.map(\.isHidden) == [true])
        #expect(try await store.search("event", limit: 2).map(\.id) == [manager.session?.id, newer.id])
    }

    @Test func searchCanBeLimitedToOneCategory() async throws {
        let store = try open()
        _ = try sessionWithMessages(in: store)
        for (category, author) in [(StreamEvent.Category.project, "claude"), (.community, "PixelPilot")] {
            #expect(try await store.search("restore", in: category, limit: 10).flatMap(\.events).map(\.author) == [author])
        }
    }

    @Test func testsAreNeverSaved() throws {
        let store = try open()
        let manager = EventManager(store: store)
        manager.startSession(isSimulated: true)
        let sample = try manager.add("Sample", source: .agent)
        manager.hide([sample.id])
        let id = try #require(manager.session?.id)
        manager.endSession()
        #expect(store.pastSessions.isEmpty)
        #expect(try store.events(in: id).isEmpty)
        #expect(manager.storageError == nil)
    }

    @Test func hiddenAndClearedEventsStayInHistoryAndStayHidden() throws {
        let manager = EventManager(store: try open())
        manager.startSession()
        let id = try #require(manager.session?.id)
        try manager.add("Cleared", source: .agent)
        manager.clearFeed()
        let hidden = try manager.add("Hidden", source: .agent)
        manager.hide([hidden.id])
        try manager.add("Visible", source: .agent)
        #expect(manager.storageError == nil)
        #expect(try open().events(in: id).map(\.isHidden) == [true, true, false])
    }

    @Test func aSessionInterruptedByACrashEndsAtItsLastEvent() throws {
        let manager = EventManager(store: try open())
        manager.startSession()
        try manager.add("First", source: .agent)
        let last = try manager.add("Last", source: .agent)

        let ended = try #require(try open().pastSessions.first?.endedAt)
        #expect(abs(ended.timeIntervalSince(last.timestamp)) < 0.001)
    }

    @Test(arguments: [(HistoryRetention.day, 1), (.week, 2), (.month, 3), (.forever, 4)])
    func retentionKeepsSessionsByWhenTheyEnded(retention: HistoryRetention, kept: Int) throws {
        let store = try open()
        let sessions = try [0.5, 6.5, 29.5, 400].map { try addSession(to: store, endedDaysAgo: $0) }
        #expect(try store.expiredSessionCount(for: retention) == sessions.count - kept)

        try store.deleteExpiredSessions(for: retention)
        #expect(store.pastSessions == Array(sessions.prefix(kept)))
        for (index, session) in sessions.enumerated() {
            #expect(try store.events(in: session.id).count == (index < kept ? 1 : 0))
        }
    }

    @Test func aLongSessionIsKeptWhenItEndedRecently() throws {
        let store = try open()
        let session = try addSession(to: store, endedDaysAgo: 0.1, lasting: 3 * day)
        try store.deleteExpiredSessions(for: .day)
        #expect(store.pastSessions == [session])
    }

    @Test func theActiveSessionIsNeverDeleted() throws {
        let store = try open()
        let active = try addSession(to: store, endedDaysAgo: nil, lasting: 400 * day)
        try store.deleteExpiredSessions(for: .day)
        #expect(try store.events(in: active.id).count == 1)
        #expect(store.pastSessions.isEmpty)
    }

    @Test func publishingContinuesWhenHistoryCannotSave() throws {
        struct BrokenStore: EventStore {
            func save(_ session: StreamSession) throws { throw CocoaError(.fileWriteOutOfSpace) }
            func save(_ events: [StreamEvent]) throws { throw CocoaError(.fileWriteOutOfSpace) }
        }
        let manager = EventManager(store: BrokenStore())
        manager.startSession()
        try manager.add("Still live", source: .agent)
        #expect(manager.feed.map(\.message) == ["Still live"])
        #expect(manager.storageError != nil)
    }
}
