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
    @ObservationIgnored private var task: Task<Void, Never>?

    init(events: EventManager) {
        self.events = events
    }

    func start() {
        guard task == nil else { return }
        errorMessage = nil
        state = .starting
        task = Task { [weak self, approvals, events] in
            defer {
                approvals.stop()
                self?.task = nil
                self?.clients = []
                if self?.state != .failed { self?.state = .stopped }
            }
            do {
                try await StreamServer.run(access: approvals.access) { message, work, client in
                    try events.publish(message, work: work, from: client.name)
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
        guard state != .stopping else { return }
        switch event {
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
