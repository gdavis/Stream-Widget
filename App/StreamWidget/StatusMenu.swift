import StreamEvents
import SwiftUI

struct StatusIcon: View {
    let events: EventManager

    var body: some View {
        Image(systemName: events.session == nil ? "record.circle" : "record.circle.fill")
            .accessibilityLabel(events.session == nil ? "Stream Widget, no session" : "Stream Widget, session running")
    }
}

struct StatusMenu: View {
    let runtime: Runtime
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        @Bindable var widget = runtime.widget
        if let current = runtime.events.session {
            Text("Session started at \(current.startedAt, format: .dateTime.hour().minute())")
            Button("End Session") { runtime.events.endSession() }
        } else {
            Text("No session running")
            Button("Start Session") { runtime.startSession() }
        }
        Divider()
        Text("Server: \(runtime.server.state.rawValue)")
        Text("Connected clients: \(runtime.server.clients.count)")
        Divider()
        Button(runtime.widget.visible ? "Hide Widget" : "Show Widget") {
            if runtime.widget.visible { runtime.widget.hide() } else { runtime.widget.show() }
        }
        Toggle("Keep Widget on Top", isOn: $widget.isAlwaysOnTop)
        Button("Dashboard…") {
            NSApp.activate()
            openWindow(id: Dashboard.windowID)
        }
        Button("Client Access…") {
            NSApp.activate()
            openSettings()
        }
        Divider()
        Button("Quit Stream Widget") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
