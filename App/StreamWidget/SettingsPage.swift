import StreamHistory
import StreamServer
import SwiftUI

struct SettingsPage: View {
    @Bindable var notifier: AgentNotifier
    let history: HistoryModel
    @State private var pending: HistoryRetention?
    @State private var expiredCount = 0

    var body: some View {
        Form {
            StartupSettings()
            Section("Notifications") {
                Toggle("Notify when an agent needs me", isOn: $notifier.isEnabled)
                Text("Silent banners for attention requests and failed tasks. They appear on your main display, so they show on stream if you capture it.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section("History") {
                Picker("Keep sessions for", selection: Binding { history.retention } set: { choose($0) }) {
                    ForEach(HistoryRetention.allCases) { Text($0.title).tag($0) }
                }
                Text("Older sessions are deleted when Stream Widget opens and when a session ends. Removing milestones from the widget keeps them in history.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if let message = history.errorMessage {
                    Text(message).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(
            "Delete ^[\(expiredCount) older session](inflect: true)?",
            isPresented: Binding { pending != nil } set: { if !$0 { pending = nil } },
            presenting: pending
        ) { retention in
            Button("Delete", role: .destructive) { history.keep(retention) }
        } message: { retention in
            Text("Sessions that ended more than \(retention.title) ago will be deleted now. You can’t undo this.")
        }
    }

    private func choose(_ retention: HistoryRetention) {
        expiredCount = history.expiredSessionCount(for: retention)
        if expiredCount > 0 { pending = retention } else { history.keep(retention) }
    }
}

private extension HistoryRetention {
    var title: String {
        switch self {
        case .day: "1 day"
        case .week: "7 days"
        case .month: "30 days"
        case .forever: "Forever"
        }
    }
}
