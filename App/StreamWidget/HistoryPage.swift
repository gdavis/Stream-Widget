import StreamEvents
import StreamHistory
import SwiftUI

struct HistoryPage: View {
    let history: HistoryModel
    let events: EventManager
    @State private var selection: StreamSession.ID?

    private var pastSessions: [StreamSession] { history.store?.pastSessions ?? [] }
    private var live: StreamSession? { events.isLive ? events.session : nil }
    private var shown: StreamSession.ID? { selection ?? live?.id ?? pastSessions.first?.id }

    var body: some View {
        HStack(spacing: 0) {
            List(selection: Binding { shown } set: { selection = $0 }) {
                if let current = live {
                    Section("Live Now") { SessionRow(session: current).tag(current.id) }
                }
                Section("Past Sessions") {
                    ForEach(pastSessions) { SessionRow(session: $0).tag($0.id) }
                }
            }
            .frame(width: 200)
            Divider()
            Group {
                if let shown, shown == live?.id || shown == events.events.first?.sessionID {
                    EventList(events: events.events)
                } else if let shown, let store = history.store {
                    PastEvents(store: store, sessionID: shown)
                } else if let message = history.errorMessage {
                    ContentUnavailableView("History unavailable", systemImage: "exclamationmark.triangle", description: Text(message))
                } else {
                    ContentUnavailableView("No sessions yet", systemImage: "clock", description: Text("Start a session to see its messages here."))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: live?.id) { _, started in
            if started != nil { selection = nil }
        }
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
    @State private var events: [StreamEvent] = []
    @State private var errorMessage: String?

    var body: some View {
        EventList(events: events)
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

    var body: some View {
        List(events) { EventRow(event: $0).textSelection(.enabled) }
            .followsLatest(events)
            .overlay {
                if events.isEmpty {
                    ContentUnavailableView("No messages", systemImage: "text.justify.leading")
                }
            }
    }
}
