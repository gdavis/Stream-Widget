import Foundation
import LocalMCP
import StreamEvents
@testable import StreamServer
import Testing

@MainActor
struct AgentPublisherTests {
    private final class Delivery: NotificationDelivery {
        var delivered: [AgentNotification] = []

        func prepare() {}
        func deliver(_ notification: AgentNotification) { delivered.append(notification) }
    }

    private let events = EventManager()
    private let delivery = Delivery()
    private let publisher: AgentPublisher
    private let session = ClientSession(client: ClientIdentity(path: "/claude", signingID: nil, team: nil)) { "com.apple.Terminal" }

    init() throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        publisher = AgentPublisher(events: events, notifier: AgentNotifier(delivery: delivery, defaults: defaults))
        events.startSession()
    }

    @Test func onlyADisconnectedAgentsUnfinishedTasksStop() throws {
        let other = ClientSession(client: session.client) { nil }
        let finished = try publisher.perform(.startTask("Finished", nil, project: nil), for: session)
        _ = try publisher.perform(.updateTask(finished.id, message: nil, status: .completed), for: session)
        let unfinished = try publisher.perform(.startTask("Unfinished", nil, project: nil), for: session)
        let running = try publisher.perform(.startTask("Running", nil, project: nil), for: other)

        publisher.end(session)
        let statuses = Dictionary(uniqueKeysWithValues: events.events.map { ($0.id, $0.status) })
        #expect(statuses == [finished.id: .completed, unfinished.id: nil, running.id: .active])
    }

    @Test func aFailedTaskNotifiesTheStreamer() throws {
        let task = try publisher.perform(.startTask("Building", nil, project: "Mimir"), for: session)
        #expect(delivery.delivered.isEmpty)
        _ = try publisher.perform(.updateTask(task.id, message: "The build broke", status: .failed), for: session)
        #expect(delivery.delivered == [
            AgentNotification(id: task.id.uuidString, title: "claude task failed", subtitle: "Mimir", body: "The build broke", hostApp: "com.apple.Terminal")
        ])
    }
}
