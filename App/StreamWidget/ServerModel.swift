import Foundation
import Observation
import StreamEvents
import StreamServer

@MainActor
@Observable
final class ServerModel {
    enum State: String {
        case stopped = "Stopped"
        case starting = "Starting"
        case listening = "Listening"
        case stopping = "Stopping"
        case failed = "Failed"
    }

    private(set) var state = State.stopped
    private(set) var errorMessage: String?
    private(set) var clients: [String] = []
    let approvals = ClientApprovals()
    @ObservationIgnored private let events: EventManager
    @ObservationIgnored private let notifier: AgentNotifier
    @ObservationIgnored private var task: Task<Void, Never>?

    init(events: EventManager, notifier: AgentNotifier) {
        self.events = events
        self.notifier = notifier
    }

    func start() {
        guard task == nil else { return }
        errorMessage = nil
        state = .starting
        task = Task { [weak self, approvals, events, notifier] in
            defer {
                approvals.stop()
                self?.task = nil
                self?.clients = []
                if self?.state != .failed { self?.state = .stopped }
            }
            do {
                try await StreamServer.run(access: approvals.access) { action, client in
                    switch action {
                    case .log(let message, let work, let project):
                        return try events.publish(message, work: work, project: project, from: client.name)
                    case .startTask(let message, let work, let project):
                        return try events.publish(message, work: work, project: project, isTask: true, from: client.name)
                    case .updateTask(let id, let message, let status):
                        let event = try events.updateTask(id, message: message, status: status, from: client.name)
                        if event.status == .failed {
                            notifier.taskFailed(
                                event.message, id: event.id, agent: client.name, project: event.project,
                                hostApp: approvals.hostApps.bundleID(for: client)
                            )
                        }
                        return event
                    }
                } alert: { message, project, client in
                    notifier.needsAttention(message, agent: client.name, project: project, hostApp: approvals.hostApps.bundleID(for: client))
                } report: { [weak self] event in
                    self?.handle(event)
                }
            } catch {
                guard !Task.isCancelled else { return }
                self?.state = .failed
                self?.errorMessage = String(describing: error)
            }
        }
    }

    @discardableResult
    func stop() -> Task<Void, Never>? {
        guard let task else { return nil }
        state = .stopping
        approvals.stop()
        task.cancel()
        return task
    }

    private func handle(_ event: ServerEvent) {
        switch event {
        case .abandoned(let tasks):
            events.abandon(tasks)
        case _ where state == .stopping:
            break
        case .listening:
            do {
                try approvals.start()
                state = .listening
            } catch {
                errorMessage = "Unable to start local client approvals. \(error.localizedDescription)"
                state = .failed
                task?.cancel()
            }
        case .sessions(let clients):
            self.clients = clients
        }
    }
}
