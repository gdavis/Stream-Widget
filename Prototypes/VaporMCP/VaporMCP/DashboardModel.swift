import AppKit
import Observation
import StreamServer

@MainActor
@Observable
final class DashboardModel {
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
    private(set) var entries: [Milestone] = []
    var opacity = 0.88
    var radius = 24.0
    @ObservationIgnored private var task: Task<Void, Never>?
    let approvals = ClientApprovals()

    func clear() {
        entries.removeAll()
    }

    func start() {
        guard task == nil else { return }
        errorMessage = nil
        state = .starting
        task = Task { [weak self, approvals] in
            defer {
                approvals.stop()
                self?.task = nil
                self?.clients = []
                if self?.state != .failed { self?.state = .stopped }
            }
            do {
                try await StreamServer.run(access: approvals.access) { [weak self] event in
                    guard let self, state != .stopping else { return }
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
                    case .milestone(let entry):
                        entries.append(entry)
                        if entries.count > 200 { entries.removeFirst() }
                    }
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
}
