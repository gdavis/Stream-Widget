import StreamEvents
import SwiftUI

struct MilestonePanel: View {
    let events: EventManager
    @State private var selection: Set<StreamEvent.ID> = []
    @State private var editing: StreamEvent?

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
                Menu("Clear", systemImage: "trash") {
                    ForEach(StreamEvent.Category.allCases, id: \.self) { category in
                        Button("Clear \(category.title)", role: .destructive) { events.clearFeed(category) }
                            .disabled(!events.feed.contains { $0.category == category })
                    }
                    Divider()
                    Button("Clear All", role: .destructive) { events.clearFeed() }
                        .disabled(events.feed.isEmpty)
                }
                .foregroundStyle(.red)
                .disabled(events.feed.isEmpty)
                .help("Remove messages from the widget's Project pane, its Community pane or both")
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
                    if let event = editable(ids) {
                        Button("Edit…", systemImage: "pencil") { editing = event }
                    }
                    if !ids.isEmpty {
                        Button("Remove from Widget", systemImage: "xmark") { remove(ids) }
                    }
                } primaryAction: { ids in
                    editing = editable(ids)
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
        .sheet(item: $editing) { EntryEditor(events: events, event: $0) }
    }

    private func editable(_ ids: Set<StreamEvent.ID>) -> StreamEvent? {
        guard ids.count == 1, let event = events.feed.first(where: { ids.contains($0.id) }), events.canEdit(event.id) else { return nil }
        return event
    }

    private func remove(_ ids: Set<StreamEvent.ID>) {
        events.hide(ids)
        selection.subtract(ids)
    }
}
