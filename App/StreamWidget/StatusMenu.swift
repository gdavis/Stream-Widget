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
    @Binding var section: AppSection
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Show Dashboard") {
            section = .dashboard
            openWindow(id: MainWindow.windowID)
            MainWindow.bringToFront()
        }
        Divider()
        if runtime.events.session == nil {
            Button("Start Session") { runtime.startSession() }
        } else {
            Button("End Session") { runtime.endSession() }
        }
        Divider()
        Button("Quit Stream Widget") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
