import Foundation
import LocalMCP
import StreamEvents
import StreamServer

@MainActor
final class Runtime {
    let history: HistoryModel
    let events: EventManager
    let server: LocalServer
    let twitch: TwitchModel
    let projects: ProjectsModel
    let promos: PromosModel
    let widget: WidgetController
    let artwork = WidgetArtwork()
    let simulator: Simulator
    let notifier = AgentNotifier(delivery: SystemNotifications())
    let reminder = SessionReminder(url: .applicationSupportDirectory.appending(path: "Stream Widget/live-session-reminder.txt"))

    init() {
        history = HistoryModel()
        events = EventManager(store: history.store)
        let agents = AgentPublisher(events: events, notifier: notifier)
        server = LocalServer(configuration: .streamWidget) {
            await agents.makeServer(for: $0)
        } onSessionEnd: {
            agents.end($0)
        }
        projects = ProjectsModel(events: events)
        promos = PromosModel(events: events)
        let images = ChatImages()
        twitch = TwitchModel(events: events, images: images)
        widget = WidgetController(events: events, promos: promos, images: images, artwork: artwork)
        simulator = Simulator(events: events, widget: widget, notifier: notifier)
        events.onAdd = { [widget] in widget.celebrate($0) }
    }

    func startSession() {
        simulator.stopStreaming()
        server.start()
        events.startSession()
        reminder.write()
        projects.watch()
        promos.restart()
        widget.show()
    }

    func endSession() {
        simulator.stopStreaming()
        events.endSession()
        reminder.remove()
        projects.watch()
        promos.restart()
        history.deleteExpiredSessions()
    }
}
