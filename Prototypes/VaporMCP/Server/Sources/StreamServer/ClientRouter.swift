import Foundation
import MCP

@MainActor
final class ClientRouter {
    private let access: ClientAccess
    private let report: Reporter
    private var routers: [UUID: Task<SessionRouter, Error>] = [:]
    private var sessions: [UUID: [String]] = [:]

    init(access: ClientAccess, report: @escaping Reporter) {
        self.access = access
        self.report = report
        access.onRevoke = { [weak self] id in self?.disconnect(id) }
    }

    func handle(_ request: HTTPRequest, grant: UUID) async throws -> HTTPResponse {
        guard access.active(grant) else { return .error(statusCode: 401, .invalidRequest("Unauthorized")) }
        let task: Task<SessionRouter, Error>
        if let existing = routers[grant] {
            task = existing
        } else {
            task = Task {
                try await SessionRouter { [weak self] event in
                    guard let self, access.active(grant) else { return }
                    if case let .sessions(names) = event {
                        sessions[grant] = names
                        report(.sessions(sessions.values.flatMap { $0 }.sorted()))
                    } else {
                        report(event)
                    }
                }
            }
            routers[grant] = task
        }
        let router = try await task.value
        guard access.active(grant) else { return .error(statusCode: 401, .invalidRequest("Unauthorized")) }
        return try await router.handle(request)
    }

    private func disconnect(_ id: UUID) {
        sessions[id] = nil
        report(.sessions(sessions.values.flatMap { $0 }.sorted()))
        if let task = routers.removeValue(forKey: id) {
            Task { await (try? task.value)?.shutdown() }
        }
    }

    func expireIdleSessions() async throws {
        while true {
            try await Task.sleep(for: .seconds(60))
            for task in routers.values {
                await (try? task.value)?.expireIdleSessions()
            }
        }
    }

    func shutdown() async {
        access.onRevoke = nil
        access.resetConnections()
        for task in routers.values { await (try? task.value)?.shutdown() }
        routers.removeAll()
        sessions.removeAll()
    }
}
