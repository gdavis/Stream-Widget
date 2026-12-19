import StreamEvents
import SwiftUI

struct MilestonePanel: View {
    let events: EventManager
    @State private var selection: Set<StreamEvent.ID> = []

    private var selected: Set<StreamEvent.ID> { selection.intersection(events.feed.map(\.id)) }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Label("Messages", systemImage: "text.justify.leading")
                    .font(.headline)
                Spacer()
                Button(selected.count > 1 ? "Remove \(selected.count)" : "Remove", systemImage: "xmark") { remove(selected) }
                    .disabled(selected.isEmpty)
                    .help("Remove the selected messages from the widget")
                Button("Clear All", systemImage: "trash", role: .destructive) { events.clearFeed() }
                    .foregroundStyle(.red)
                    .disabled(events.feed.isEmpty)
                    .help("Remove every message from both panes of the widget")
            }
            if let error = events.storageError {
                Text("Some of this session isn’t saved to history. \(error)")
                    .font(.callout)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            EntryComposer(events: events)
            List(events.feed, selection: $selection) { EventRow(event: $0) }
                .followsLatest(events.feed)
                .contextMenu(forSelectionType: StreamEvent.ID.self) { ids in
                    if !ids.isEmpty {
                        Button("Remove from Widget", systemImage: "xmark") { remove(ids) }
                    }
                }
                .onDeleteCommand { remove(selected) }
                .overlay {
                    if events.feed.isEmpty {
                        ContentUnavailableView("No messages yet", systemImage: "terminal",
                            description: Text("Add your own above, or let approved agents publish during a session."))
                    }
                }
                .clipShape(.rect(cornerRadius: 12))
        }
    }

    private func remove(_ ids: Set<StreamEvent.ID>) {
        events.hide(ids)
        selection.subtract(ids)
    }
}
