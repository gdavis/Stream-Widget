import SwiftUI

struct ApprovalPrompt: View {
    let approvals: ClientApprovals
    @State private var showsTimeout = false

    var body: some View {
        if let item = approvals.pending.first {
            VStack(alignment: .leading, spacing: 14) {
                Label("Allow access to Stream Widget?", systemImage: "lock.open")
                    .font(.title2.bold())
                Text("This client can publish messages to the widget visible on your stream.")
                GroupBox {
                    ClientDetails(client: item.caller.identity)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(6)
                }
                Text("Launch chain · \(item.caller.chain.map { "\($0.name) (\($0.pid))" }.joined(separator: " ← "))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if item.caller.process.isInterpreter {
                    Text("The script’s identity is unknown. Other scripts use the same runtime, so Always Allow isn’t available.")
                        .foregroundStyle(.orange)
                }
                if item.reply == nil {
                    Text("The client stopped waiting. Choose an option, then reconnect. Allow Once works for the next 2 minutes.")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Button("Deny", role: .cancel) { approvals.deny(item.id) }
                        .keyboardShortcut(.cancelAction)
                    Spacer()
                    Button("Allow Once") { approvals.approve(item.id, persist: false) }
                    Button("Always Allow") { approvals.approve(item.id, persist: true) }
                        .disabled(!item.caller.canRemember)
                        .buttonStyle(.borderedProminent)
                }
            }
            .frame(width: 420, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(22)
            .onChange(of: item.reply == nil, initial: true) { _, stoppedWaiting in
                showsTimeout = stoppedWaiting
            }
            .alert("The client stopped waiting", isPresented: $showsTimeout) {
            } message: {
                Text("It isn’t connected. Choose an option in the access request, then reconnect the client.")
            }
        }
    }
}
