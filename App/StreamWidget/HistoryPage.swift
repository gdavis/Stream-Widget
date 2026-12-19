import StreamEvents
import StreamHistory
import SwiftUI

struct HistoryPage: View {
    let history: HistoryModel
    let events: EventManager
    @State private var selection: StreamSession.ID?
    /// The search result to show in its session.
    @State private var focus: StreamEvent.ID?
    @State private var searchText = ""
    @State private var category: StreamEvent.Category?

    private var isSearching: Bool { !searchText.trimmingCharacters(in: .whitespaces).isEmpty }
    private var pastSessions: [StreamSession] { history.store?.pastSessions ?? [] }
    private var live: StreamSession? { events.isLive ? events.session : nil }
    private var shown: StreamSession.ID? { selection ?? live?.id ?? pastSessions.first?.id }

    var body: some View {
        HStack(spacing: 0) {
            Group {
                if isSearching, let store = history.store {
                    SearchResults(store: store, text: searchText, category: category) { event in
                        selection = event.sessionID
                        focus = event.id
                    }
                } else {
                    sessions
                }
            }
            .frame(width: 240)
            Divider()
            Group {
                if let shown, shown == live?.id || shown == events.events.first?.sessionID {
                    EventList(events: events.events, focus: focus)
                } else if let shown, let store = history.store {
                    PastEvents(store: store, sessionID: shown, focus: focus)
                } else if let message = history.errorMessage {
                    ContentUnavailableView("History unavailable", systemImage: "exclamationmark.triangle", description: Text(message))
                } else {
                    ContentUnavailableView("No sessions yet", systemImage: "clock", description: Text("Start a session to see its messages here."))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: live?.id) { _, started in
            if started != nil { choose(nil) }
        }
        .searchable(text: $searchText, placement: .toolbar, prompt: "Search all sessions")
        .searchScopes($category) {
            Text("Everything").tag(StreamEvent.Category?.none)
            ForEach(StreamEvent.Category.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
        }
    }

    private var sessions: some View {
        List(selection: Binding { shown } set: { choose($0) }) {
            if let current = live {
                Section("Live Now") { SessionRow(session: current).tag(current.id) }
            }
            Section("Past Sessions") {
                ForEach(pastSessions) { SessionRow(session: $0).tag($0.id) }
            }
        }
    }

    private func choose(_ session: StreamSession.ID?) {
        selection = session
        focus = nil
    }
}

private struct SessionRow: View {
    let session: StreamSession

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(session.startedAt, format: .dateTime.weekday().month().day().hour().minute())
            Group {
                if let endedAt = session.endedAt {
                    Text(Duration.seconds(endedAt.timeIntervalSince(session.startedAt)), format: .units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
                } else {
                    Text(session.startedAt, style: .timer).monospacedDigit()
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}

private struct PastEvents: View {
    let store: HistoryStore
    let sessionID: StreamSession.ID
    let focus: StreamEvent.ID?
    @State private var events: [StreamEvent] = []
    @State private var errorMessage: String?

    var body: some View {
        EventList(events: events, focus: focus)
            .overlay {
                if let errorMessage {
                    ContentUnavailableView("Couldn’t load this session", systemImage: "exclamationmark.triangle", description: Text(errorMessage))
                }
            }
            .task(id: sessionID) {
                do {
                    events = try store.events(in: sessionID)
                    errorMessage = nil
                } catch {
                    events = []
                    errorMessage = error.localizedDescription
                }
            }
    }
}

private struct EventList: View {
    let events: [StreamEvent]
    let focus: StreamEvent.ID?

    var body: some View {
        Group {
            if let focus {
                ScrollViewReader { proxy in
                    list.onChange(of: [focus, events.first?.id], initial: true) {
                        Task { proxy.scrollTo(focus, anchor: .center) }
                    }
                }
            } else {
                list.followsLatest(events)
            }
        }
        .overlay {
            if events.isEmpty {
                ContentUnavailableView("No messages", systemImage: "text.justify.leading")
            }
        }
    }

    private var list: some View {
        List(events) { event in
            EventRow(event: event)
                .textSelection(.enabled)
                .listRowBackground(event.id == focus ? Color.accentColor.opacity(0.3) : nil)
        }
    }
}
