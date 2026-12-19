import SwiftUI
import StreamServer

struct AccessSettings: View {
    static let windowID = "clientAccess"
    let approvals: ClientApprovals

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Authorized Clients", systemImage: "person.badge.key")
                .font(.title2.bold())
            Text("Removing a client disconnects its sessions. It must ask again before publishing.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            List(approvals.access.grants) { grant in
                HStack(spacing: 12) {
                    ClientDetails(client: grant.client)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 6) {
                        Button("Remove", role: .destructive) { approvals.revoke(grant) }
                            .buttonStyle(.bordered)
                            .accessibilityLabel("Remove access for \(grant.client.path)")
                        Text(grant.persistent ? "Always" : "Session only")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 6)
            }
            .listStyle(.inset)
            .overlay {
                if approvals.access.grants.isEmpty {
                    ContentUnavailableView("No authorized clients", systemImage: "lock",
                        description: Text("Connect an MCP client to request access."))
                }
            }
            if let message = approvals.errorMessage {
                Text(message).foregroundStyle(.red)
            }
            if let path = Bundle.main.executablePath {
                HStack {
                    Text("Configure your local MCP client with this build’s header helper.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Copy Helper Command") {
                        let board = NSPasteboard.general
                        board.clearContents()
                        board.setString("'\(path.replacingOccurrences(of: "'", with: "'\\''"))' --mcp-headers", forType: .string)
                    }
                }
            }
        }
        .padding(20)
        .frame(width: 570, height: 400)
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
