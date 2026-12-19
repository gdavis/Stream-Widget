import StreamEvents

@MainActor
final class Runtime {
    let history: HistoryModel
    let events: EventManager
    let server: ServerModel
    let twitch: TwitchModel
    let widget: WidgetController
    let simulator: Simulator

    init() {
        history = HistoryModel()
        events = EventManager(store: history.store)
        server = ServerModel(events: events)
        twitch = TwitchModel(events: events)
        widget = WidgetController(events: events)
        simulator = Simulator(events: events, widget: widget)
    }

    func startSession() {
        simulator.stopStreaming()
        server.start()
        events.startSession()
        widget.show()
    }

    func endSession() {
        simulator.stopStreaming()
        events.endSession()
        history.deleteExpiredSessions()
    }
}
