import StreamAgents
import SwiftUI

/// What setting up or removing an agent would change, before it happens.
struct AgentSetupPreview: View {
    let preview: AgentSetupModel.Preview
    let perform: () -> Void
    @Environment(\.dismiss) private var dismiss

    private var isInstalling: Bool { preview.action == .install }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(isInstalling ? "Set up \(preview.agent.name) with this copy" : "Remove Stream Widget from \(preview.agent.name)")
                    .font(.headline)
                Text("Nothing has changed yet. Red lines will be removed, and green lines will be added.")
                    .foregroundStyle(.secondary)
                if preview.endsAccess {
                    Text("\(preview.agent.name) will also lose its access to Stream Widget.")
                        .foregroundStyle(.secondary)
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(preview.changes) { ConfigChangeView(change: $0) }
                }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isInstalling ? "Set Up" : "Remove") {
                    perform()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 620, height: 440)
    }
}

private struct ConfigChangeView: View {
    let change: ConfigChange

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text((change.url.path as NSString).abbreviatingWithTildeInPath)
                .font(.callout.bold())
            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(change.lines) { line in
                        Text("\(line.isAdded ? "+" : "−") \(line.text)")
                            .foregroundStyle(line.isAdded ? .green : .red)
                            .accessibilityLabel("\(line.isAdded ? "Added" : "Removed"): \(line.text)")
                    }
                }
                .font(.callout.monospaced())
                .textSelection(.enabled)
                .padding(8)
            }
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 6))
        }
    }
}
