import StreamServer
import SwiftUI

struct AgentsSection: View {
    let approvals: ClientApprovals

    var body: some View {
        Section {
            ForEach(approvals.access.grants) { grant in
                HStack(spacing: 12) {
                    ClientDetails(client: grant.client)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 6) {
                        Button("Remove", role: .destructive) { approvals.revoke(grant) }
                            .accessibilityLabel("Remove access for \(grant.client.path)")
                        Text(grant.persistent ? "Always" : "Session only")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if approvals.access.grants.isEmpty {
                Text("No agents yet. An agent asks for access the first time it connects.")
                    .foregroundStyle(.secondary)
            }
            if let message = approvals.errorMessage {
                Text(message).foregroundStyle(.red)
            }
            if let path = Bundle.main.executablePath {
                LabeledContent("Set up a new agent with this build’s header helper") {
                    Button("Copy Helper Command") {
                        let board = NSPasteboard.general
                        board.clearContents()
                        board.setString("'\(path.replacingOccurrences(of: "'", with: "'\\''"))' --mcp-headers", forType: .string)
                    }
                }
            }
        } header: {
            Text("Agents")
        } footer: {
            Text("Removing an agent disconnects it. It must ask again before publishing.")
        }
    }
}

struct ClientDetails: View {
    let client: ClientIdentity

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(URL(filePath: client.path).lastPathComponent)
                .font(.headline)
            Text(client.path)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
            if let team = client.team, let identifier = client.signingID {
                Text("\(identifier) · Team \(team)").font(.caption)
            } else {
                Label("Executable path only · publisher unverified", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
    }
}
