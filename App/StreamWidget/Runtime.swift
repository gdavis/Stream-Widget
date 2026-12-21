import Foundation
import StreamEvents
import StreamServer

@MainActor
final class Runtime {
    let history: HistoryModel
    let events: EventManager
    let server: ServerModel
    let twitch: TwitchModel
    let projects: ProjectsModel
    let widget: WidgetController
    let simulator: Simulator
    let notifier = AgentNotifier(delivery: SystemNotifications())
    let reminder = SessionReminder(url: .applicationSupportDirectory.appending(path: "Stream Widget/live-session-reminder.txt"))

    init() {
        history = HistoryModel()
        events = EventManager(store: history.store)
        server = ServerModel(events: events, notifier: notifier)
        projects = ProjectsModel(events: events)
        let images = ChatImages()
        twitch = TwitchModel(events: events, images: images)
        widget = WidgetController(events: events, images: images)
        simulator = Simulator(events: events, widget: widget, notifier: notifier)
        events.onAdd = { [widget] in widget.celebrate($0) }
    }

    func startSession() {
        simulator.stopStreaming()
        server.start()
        events.startSession()
        reminder.write()
        projects.watch()
        widget.show()
    }

    func endSession() {
        simulator.stopStreaming()
        events.endSession()
        reminder.remove()
        projects.watch()
        history.deleteExpiredSessions()
    }
}
