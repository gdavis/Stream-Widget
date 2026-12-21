import Foundation
import MCP

@MainActor
final class ClientRouter {
    private let access: ClientAccess
    private let publish: Publisher
    private let alert: Alerter
    private let report: Reporter
    private var routers: [UUID: Task<SessionRouter, Error>] = [:]
    private var sessions: [UUID: [String]] = [:]

    init(access: ClientAccess, publish: @escaping Publisher, alert: @escaping Alerter, report: @escaping Reporter) {
        self.access = access
        self.publish = publish
        self.alert = alert
        self.report = report
        access.onRevoke = { [weak self] id in self?.disconnect(id) }
    }

    func handle(_ request: HTTPRequest, grant: UUID) async throws -> HTTPResponse {
        guard access.active(grant) else { return .error(statusCode: 401, .invalidRequest("Unauthorized")) }
        let task: Task<SessionRouter, Error>
        if let existing = routers[grant] {
            task = existing
        } else {
            task = Task { [weak self] in
                try await SessionRouter { [weak self] action in
                    guard let self, let client = access.client(for: grant) else { throw CancellationError() }
                    return try publish(action, client)
                } alert: { [weak self] message, project in
                    guard let self, let client = access.client(for: grant) else { return }
                    alert(message, project, client)
                } report: { [weak self] event in
                    guard let self else { return }
                    guard case let .sessions(names) = event else { return report(event) }
                    guard access.active(grant) else { return }
                    sessions[grant] = names
                    report(.sessions(sessions.values.flatMap { $0 }.sorted()))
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
