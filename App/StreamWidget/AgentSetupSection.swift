import StreamAgents
import SwiftUI

/// Sets up each agent with this copy of the app in one click, and has what other apps need.
struct AgentSetupSection: View {
    let setup: AgentSetupModel
    @State private var preview: AgentSetupModel.Preview?

    var body: some View {
        Section {
            ForEach(setup.rows) { row in
                AgentSetupRow(row: row) {
                    Task { preview = await setup.preview(row) }
                } perform: {
                    Task { await setup.perform(row) }
                }
            }
            LabeledContent {
            } label: {
                Text("T3 Code")
                Text("Works through Claude Code and Codex, so set those up. If you added Stream Widget to T3 Code’s own settings, remove it there.")
            }
            DisclosureGroup("Set it up yourself") {
                Text("For any other app, add an MCP server that runs this command.")
                    .foregroundStyle(.secondary)
                CopyRow(title: "Command", text: setup.connection.executable)
                CopyRow(title: "Arguments", text: setup.connection.arguments.joined(separator: " "))
            }
        } header: {
            SectionHeader(
                title: "Set up agents",
                subtitle: "You’re running \(AppCopy(executable: setup.connection.executable).name). Agents start the copy they’re set up with."
            )
        } footer: {
            HStack(alignment: .firstTextBaseline) {
                Text("Files are backed up before they’re edited. Remove takes out only what Stream Widget added. An agent also loses its access once none of its profiles are set up.")
                Spacer()
                Button("Show Backups") { NSWorkspace.shared.open(setup.backups.folder) }
                    .buttonStyle(.link)
                    .disabled(!setup.hasBackups)
            }
        }
        .task { await setup.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await setup.refresh() }
        }
        .sheet(item: $preview) { preview in
            AgentSetupPreview(preview: preview) { Task { await setup.perform(preview) } }
        }
    }
}

private struct AgentSetupRow: View {
    let row: AgentSetupModel.Row
    let showPreview: () -> Void
    let perform: () -> Void

    var body: some View {
        LabeledContent {
            Button("Preview…", action: showPreview)
                .buttonStyle(.link)
                .accessibilityLabel("Preview changes for \(row.agent.name)")
                .disabled(!isEnabled)
            Button(buttonTitle, action: perform)
                .accessibilityLabel("\(buttonTitle), \(row.agent.name)")
                .disabled(!isEnabled)
        } label: {
            Text(row.agent.name)
            Text(row.error ?? detail)
                .foregroundStyle(row.error == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
        }
    }

    private var isEnabled: Bool { row.status != nil && row.status != .notFound }

    private var buttonTitle: String {
        switch row.status {
        case .installed: "Remove"
        case .outdated: "Update"
        case .elsewhere: "Use This Copy"
        case .notFound, .notInstalled, nil: "Install"
        }
    }

    private var detail: String {
        switch row.status {
        case .notFound: "Not found on this Mac"
        case .notInstalled: "Not set up"
        case .outdated: "Needs an update"
        case .elsewhere(let copy): copy.exists ? "Set up with \(copy.name)" : "Set up with \(copy.name), which is gone"
        case .installed: row.wasJustInstalled ? row.agent.nextStep : "Set up with this copy"
        case nil: "Checking…"
        }
    }
}

private struct CopyRow: View {
    let title: String
    let text: String

    var body: some View {
        LabeledContent(title) {
            Text(text)
                .font(.callout.monospaced())
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(text)
            Button("Copy \(title)", systemImage: "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
        }
    }
}
