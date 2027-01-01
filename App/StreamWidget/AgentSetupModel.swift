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
        let endsAccess: Bool

        var id: String { agent.id }
    }

    private(set) var rows: [Row] = []
    private(set) var hasBackups = false
    let connection: AgentConnection
    let backups: ConfigBackups

    @ObservationIgnored private let approvals: ClientApprovals
    @ObservationIgnored private let home: URL

    init(connection: AgentConnection, backups: ConfigBackups, approvals: ClientApprovals, home: URL = .homeDirectory) {
        self.connection = connection
        self.backups = backups
        self.approvals = approvals
        self.home = home
        findAgents()
    }

    private func findAgents() {
        rows = AgentConfiguration.all(home: home, connection: connection).map { agent in
            rows.first { $0.id == agent.id } ?? Row(agent: agent)
        }
    }

    func refresh() async {
        findAgents()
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
            return try await Self.preview(row.action, of: row.agent, among: rows.map(\.agent))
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
            if preview.endsAccess {
                approvals.grants.filter { $0.client.name.lowercased().hasPrefix(preview.agent.client) }.forEach(approvals.revoke)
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
    private static func preview(
        _ action: AgentConfiguration.Action, of agent: AgentConfiguration, among agents: [AgentConfiguration]
    ) async throws -> Preview {
        Preview(
            agent: agent, action: action, changes: try agent.changes(for: action),
            endsAccess: try action == .remove && agent.isLastProfile(in: agents)
        )
    }

    @concurrent
    private static func apply(_ changes: [ConfigChange], to agent: AgentConfiguration, backups: ConfigBackups) async throws {
        try backups.apply(changes, to: agent.name)
    }
}
