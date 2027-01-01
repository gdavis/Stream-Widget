import StreamEvents
import SwiftUI

enum AppSection: CaseIterable, Identifiable {
    case dashboard, widget, promos, speech, history, simulator, integrations, settings

    var id: Self { self }

    var title: String {
        switch self {
        case .dashboard: "Dashboard"
        case .history: "History"
        case .simulator: "Simulator"
        case .integrations: "Integrations"
        case .widget: "Widget"
        case .promos: "Promos"
        case .speech: "Read Aloud"
        case .settings: "Settings"
        }
    }

    var icon: String {
        switch self {
        case .dashboard: "gauge.with.dots.needle.50percent"
        case .history: "clock"
        case .simulator: "testtube.2"
        case .integrations: "puzzlepiece.extension"
        case .widget: "macwindow"
        case .promos: "megaphone"
        case .speech: "speaker.wave.2.bubble"
        case .settings: "gearshape"
        }
    }
}

struct MainWindow: View {
    static let windowID = "main"
    let runtime: Runtime
    @Binding var section: AppSection

    static func bringToFront() {
        NSApp.activate()
        guard let window = NSApp.windows.first(where: { $0.identifier?.rawValue == windowID }) else { return }
        window.collectionBehavior.insert(.moveToActiveSpace)
        // macOS can ignore the activation request, which would leave the window behind other apps
        window.orderFrontRegardless()
        window.makeKey()
    }

    var body: some View {
        NavigationSplitView {
            List(AppSection.allCases, selection: Binding<AppSection?> { section } set: { section = $0 ?? section }) { item in
                Label(item.title, systemImage: item.icon)
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 180, max: 240)
        } detail: {
            Group {
                switch section {
                case .dashboard: Dashboard(runtime: runtime, section: $section)
                case .history: HistoryPage(history: runtime.history, events: runtime.events)
                case .simulator: SimulatorPage(runtime: runtime)
                case .integrations:
                    IntegrationsPage(
                        twitch: runtime.twitch, approvals: runtime.server.approvals, agentSetup: runtime.agentSetup, projects: runtime.projects
                    )
                case .widget: WidgetPage(widget: runtime.widget, artwork: runtime.artwork)
                case .promos: PromosPage(promos: runtime.promos, widget: runtime.widget)
                case .speech: SpeechPage(speech: runtime.speech, twitch: runtime.twitch)
                case .settings: SettingsPage(notifier: runtime.notifier, history: runtime.history)
                }
            }
            .navigationTitle(section.title)
            .frame(minWidth: 520, minHeight: 480)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                BreakMenu(events: runtime.events)
            }
            ToolbarItem(placement: .primaryAction) {
                WidgetToggle(widget: runtime.widget)
            }
        }
        .onDisappear { section = .dashboard }
    }
}

private struct BreakMenu: View {
    private static let durations = [5, 10, 15, 20, 30]
    let events: EventManager

    var body: some View {
        Menu {
            ForEach(Self.durations, id: \.self) { minutes in
                Button("\(minutes) Minutes") { startBreak(minutes: minutes) }
            }
        } label: {
            Label("Break", systemImage: "cup.and.saucer")
        }
        .disabled(events.session == nil)
        .help(events.session == nil ? "Start a session to post a break message" : "Post a break message to the widget’s Project pane")
    }

    private func startBreak(minutes: Int) {
        let end = Date.now.addingTimeInterval(TimeInterval(minutes * 60))
        _ = try? events.add("Taking a \(minutes)-minute break, back at \(end.formatted(date: .omitted, time: .shortened))", source: .manual)
    }
}

private struct WidgetToggle: View {
    let widget: WidgetController

    var body: some View {
        let title: String = widget.visible ? "Hide Widget" : "Show Widget"
        Toggle(isOn: Binding { widget.visible } set: { $0 ? widget.show() : widget.hide() }) {
            Label(title, systemImage: widget.visible ? "eye" : "eye.slash")
        }
        .help(title)
    }
}
