import Foundation
import LocalMCP
import Observation
import StreamAgents

/// Tracks which copy of Stream Widget each agent is set up with, and sets up or removes this one.
@MainActor
@Observable
final class AgentSetupModel {
    struct Row: Identifiable {
        let agent: AgentConfiguration
        var status: AgentConfiguration.Status?
        var error: String?
        var wasJustInstalled = false

        var id: String { agent.id }
        /// What the row's button does.
        var action: AgentConfiguration.Action { status == .installed ? .remove : .install }
    }

    struct Preview: Identifiable {
        let agent: AgentConfiguration
        let action: AgentConfiguration.Action
        let changes: [ConfigChange]

        var id: String { agent.id }
    }

    private(set) var rows: [Row]
    private(set) var hasBackups = false
    let connection: AgentConnection
    let backups: ConfigBackups

    @ObservationIgnored private let approvals: ClientApprovals

    init(connection: AgentConnection, backups: ConfigBackups, approvals: ClientApprovals, home: URL = .homeDirectory) {
        rows = AgentConfiguration.all(home: home, connection: connection).map { Row(agent: $0) }
        self.connection = connection
        self.backups = backups
        self.approvals = approvals
    }

    func refresh() async {
        hasBackups = FileManager.default.fileExists(atPath: backups.folder.path)
        for row in rows {
            let result = await Self.status(of: row.agent)
            update(row.id) {
                switch result {
                case .success(let status):
                    $0.status = status
                    $0.error = nil
                case .failure(let error):
                    $0.status = nil
                    $0.error = error.localizedDescription
                }
            }
        }
    }

    func preview(_ row: Row) async -> Preview? {
        do {
            return Preview(agent: row.agent, action: row.action, changes: try await Self.changes(for: row.action, to: row.agent))
        } catch {
            update(row.id) { $0.error = error.localizedDescription }
            return nil
        }
    }

    func perform(_ row: Row) async {
        guard let preview = await preview(row) else { return }
        await perform(preview)
    }

    func perform(_ preview: Preview) async {
        do {
            try await Self.apply(preview.changes, to: preview.agent, backups: backups)
            if preview.action == .remove {
                approvals.grants.filter { $0.client.name.lowercased().hasPrefix(preview.id) }.forEach(approvals.revoke)
            }
            await refresh()
            update(preview.id) { $0.wasJustInstalled = preview.action == .install }
        } catch {
            await refresh()
            update(preview.id) { $0.error = error.localizedDescription }
        }
    }

    private func update(_ id: Row.ID, _ change: (inout Row) -> Void) {
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        change(&rows[index])
    }

    @concurrent
    private static func status(of agent: AgentConfiguration) async -> Result<AgentConfiguration.Status, any Error> {
        Result { try agent.status() }
    }

    @concurrent
    private static func changes(for action: AgentConfiguration.Action, to agent: AgentConfiguration) async throws -> [ConfigChange] {
        try agent.changes(for: action)
    }

    @concurrent
    private static func apply(_ changes: [ConfigChange], to agent: AgentConfiguration, backups: ConfigBackups) async throws {
        try backups.apply(changes, to: agent.name)
    }
}
