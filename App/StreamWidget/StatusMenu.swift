import StreamEvents
import SwiftUI

struct StatusIcon: View {
    let events: EventManager

    var body: some View {
        Image(systemName: events.isLive ? "record.circle.fill" : "record.circle")
            .accessibilityLabel(events.isLive ? "Stream Widget, session running" : "Stream Widget, no session")
    }
}

struct StatusMenu: View {
    let runtime: Runtime
    let showDashboard: () -> Void

    var body: some View {
        Button("Show Dashboard", action: showDashboard)
        if runtime.widget.visible {
            Button("Hide Widget") { runtime.widget.hide() }
        } else {
            Button("Show Widget") { runtime.widget.show() }
        }
        Divider()
        if runtime.events.isLive {
            Button("End Session") { runtime.endSession() }
        } else {
            Button("Start Session") { runtime.startSession() }
        }
        Divider()
        Button("Quit Stream Widget") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
