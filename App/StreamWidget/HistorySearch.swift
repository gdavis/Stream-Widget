import StreamEvents
import StreamHistory
import SwiftUI

struct SearchResults: View {
    private struct Query: Equatable {
        let text: String
        let category: StreamEvent.Category?
    }

    private static let limit = 500
    let store: HistoryStore
    let text: String
    let category: StreamEvent.Category?
    let select: (StreamEvent) -> Void
    @State private var selection: StreamEvent.ID?
    @State private var matches: [SessionMatches] = []
    @State private var searched: Query?
    @State private var errorMessage: String?

    private var query: Query { Query(text: text, category: category) }
    private var count: Int { matches.reduce(0) { $0 + $1.events.count } }

    var body: some View {
        List(selection: $selection) {
            ForEach(matches) { match in
                Section {
                    ForEach(match.events) { MatchRow(event: $0) }
                } header: {
                    Text(match.session.startedAt, format: .dateTime.weekday().month().day().hour().minute())
                }
            }
            if count == Self.limit {
                Text("Showing the newest \(Self.limit) matches. Add a word to narrow them down.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .selectionDisabled()
            }
        }
        .overlay {
            if let errorMessage {
                ContentUnavailableView("Couldn’t search history", systemImage: "exclamationmark.triangle", description: Text(errorMessage))
            } else if matches.isEmpty, searched == query {
                ContentUnavailableView.search(text: text)
            }
        }
        .onChange(of: selection) {
            guard let event = matches.lazy.flatMap(\.events).first(where: { $0.id == selection }) else { return }
            select(event)
        }
        .task(id: query) {
            // waits for a pause in typing
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            do {
                let found = try await store.search(text, in: category, limit: Self.limit)
                guard !Task.isCancelled else { return }
                matches = found
                errorMessage = nil
            } catch {
                matches = []
                errorMessage = error.localizedDescription
            }
            searched = query
        }
    }
}

private struct MatchRow: View {
    let event: StreamEvent

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            EventIcon(event: event).frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.message)
                    .strikethrough(event.isHidden)
                    .foregroundStyle(event.isHidden ? .secondary : .primary)
                    .lineLimit(3)
                HStack(spacing: 4) {
                    Text("\(event.sender) · \(Text(event.timestamp, style: .time))").lineLimit(1)
                    TaskStatus(event: event)
                    if event.isHidden { Text("· Removed") }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }
}
