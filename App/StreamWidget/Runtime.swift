import StreamEvents

@MainActor
final class Runtime {
    let history: HistoryModel
    let events: EventManager
    let server: ServerModel
    let widget: WidgetController

    init() {
        history = HistoryModel()
        events = EventManager(store: history.store)
        server = ServerModel(events: events)
        widget = WidgetController(events: events)
    }

    func startSession() {
        server.start()
        events.startSession()
        widget.show()
    }

    func endSession() {
        events.endSession()
        history.deleteExpiredSessions()
    }
}
