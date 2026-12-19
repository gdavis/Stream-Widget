import StreamHistory
import SwiftUI

struct SettingsPage: View {
    @Bindable var widget: WidgetController
    let twitch: TwitchModel
    let history: HistoryModel
    @State private var pending: HistoryRetention?
    @State private var expiredCount = 0

    var body: some View {
        Form {
            Section("Widget") {
                Toggle("Keep on top of other windows", isOn: $widget.isAlwaysOnTop)
                Toggle("Show the community pane", isOn: $widget.showsCommunity)
                Picker("Line limit for community messages", selection: $widget.communityLineLimit) {
                    Text("None").tag(Int?.none)
                    Divider()
                    ForEach(1...10, id: \.self) { Text("^[\($0) line](inflect: true)").tag(Int?.some($0)) }
                }
                LabeledContent("Background opacity") {
                    Slider(value: $widget.opacity, in: 0...1).accessibilityLabel("Background opacity")
                    Text(widget.opacity, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
                LabeledContent("Corner radius") {
                    Slider(value: $widget.radius, in: 0...40).accessibilityLabel("Corner radius")
                    Text("\(Int(widget.radius)) pt")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
            }
            TwitchSettings(twitch: twitch)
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
