import Foundation
import LocalMCP
import MCP
import StreamEvents

/// Something an agent asks to show on stream.
enum AgentAction: Sendable {
    case log(String, StreamEvent.Work?, project: String?)
    case startTask(String, StreamEvent.Work?, project: String?)
    case updateTask(UUID, message: String?, status: StreamEvent.Status?)
}

/// Publishes what connected agents report, and tells the streamer when one needs them.
@MainActor
public final class AgentPublisher {
    private let events: EventManager
    private let notifier: AgentNotifier
    private var activeTasks: [ClientSession.ID: Set<StreamEvent.ID>] = [:]

    public init(events: EventManager, notifier: AgentNotifier) {
        self.events = events
        self.notifier = notifier
    }

    public func makeServer(for session: ClientSession) async -> Server {
        await .widget(
            perform: { try await self.perform($0, for: session) },
            alert: { message, project in
                await self.notifier.needsAttention(message, agent: session.client.name, project: project, hostApp: session.hostApp)
            }
        )
    }

    /// Stops the tasks that a session's agent didn't finish.
    public func end(_ session: ClientSession) {
        if let tasks = activeTasks.removeValue(forKey: session.id), !tasks.isEmpty { events.abandon(tasks) }
    }

    func perform(_ action: AgentAction, for session: ClientSession) throws -> StreamEvent {
        let agent = session.client.name
        let event: StreamEvent
        switch action {
        case .log(let message, let work, let project):
            return try events.publish(message, work: work, project: project, from: agent)
        case .startTask(let message, let work, let project):
            event = try events.publish(message, work: work, project: project, isTask: true, from: agent)
        case .updateTask(let id, let message, let status):
            event = try events.updateTask(id, message: message, status: status, from: agent)
        }
        if event.status == .active {
            activeTasks[session.id, default: []].insert(event.id)
        } else {
            activeTasks[session.id]?.remove(event.id)
        }
        if event.status == .failed {
            notifier.taskFailed(event.message, id: event.id, agent: agent, project: event.project, hostApp: session.hostApp)
        }
        return event
    }
}
