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
    @Binding var section: AppSection
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Show Dashboard") {
            section = .dashboard
            openWindow(id: MainWindow.windowID)
            MainWindow.bringToFront()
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
