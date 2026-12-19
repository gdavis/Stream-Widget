import StreamEvents

@MainActor
final class Runtime {
    let events: EventManager
    let server: ServerModel
    let widget: WidgetController

    init() {
        events = EventManager()
        server = ServerModel(events: events)
        widget = WidgetController(events: events)
    }

    func startSession() {
        server.start()
        events.startSession()
        widget.show()
    }
}
