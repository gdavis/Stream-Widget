import StreamEvents
import StreamServer
import SwiftUI

struct Dashboard: View {
    static let windowID = "dashboard"
    let runtime: Runtime

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SessionPanel(runtime: runtime)
            ServerPanel(server: runtime.server)
            History(events: runtime.events)
            AppearancePanel(widget: runtime.widget)
        }
        .padding(24)
        .frame(minWidth: 510, minHeight: 560)
    }
}

private struct SessionPanel: View {
    let runtime: Runtime

    var body: some View {
        HStack(spacing: 10) {
            if let current = runtime.events.session {
                Label("Session Running", systemImage: "record.circle.fill")
                    .font(.title2.bold())
                Text(current.startedAt, style: .timer)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Spacer()
                Button("End Session") { runtime.events.endSession() }
            } else {
                Label("No Session Running", systemImage: "record.circle")
                    .font(.title2.bold())
                Spacer()
                Button("Start Session") { runtime.startSession() }
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}

private struct ServerPanel: View {
    let server: ServerModel

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(server.state == .listening ? Color.green : .orange)
                        .frame(width: 8, height: 8)
                    Text("Server \(server.state.rawValue)").font(.headline)
                    Spacer()
                    SettingsLink {
                        Label("Client Access", systemImage: "person.badge.key")
                    }
                    Button(server.state == .listening ? "Stop Server" : "Start Server") {
                        if server.state == .listening { server.stop() } else { server.start() }
                    }
                    .disabled(server.state == .starting || server.state == .stopping)
                }
                Divider()
                HStack {
                    Text("Clients (\(server.clients.count))")
                    Text(server.clients.isEmpty ? "None connected" : server.clients.joined(separator: ", "))
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(StreamServer.endpoint)
                        .font(.callout.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                if let error = server.errorMessage {
                    Text(error).font(.callout).foregroundStyle(.red).textSelection(.enabled)
                }
            }
            .padding(8)
        }
    }
}

private struct History: View {
    let events: EventManager

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Label("Milestones", systemImage: "text.justify.leading")
                    .font(.headline)
                Spacer()
                Button("Clear") { events.clearFeed() }
                    .disabled(events.feed.isEmpty)
                    .help("Clear the widget. The session keeps its events.")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(events.feed) { event in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(event.timestamp, style: .time)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                            Text(event.message).textSelection(.enabled)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .defaultScrollAnchor(.bottom)
            .overlay {
                if events.feed.isEmpty {
                    ContentUnavailableView("No milestones yet", systemImage: "terminal",
                        description: Text("Approved agents can publish while a session is running."))
                }
            }
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
        }
    }
}

private struct AppearancePanel: View {
    @Bindable var widget: WidgetController

    var body: some View {
        GroupBox {
            VStack(spacing: 12) {
                HStack {
                    Text(WidgetController.title).font(.headline)
                    Spacer()
                    Button("Show Widget") { widget.show() }
                    Button("Hide") { widget.hide() }.disabled(!widget.visible)
                }
                Toggle("Keep on top of other windows", isOn: $widget.isAlwaysOnTop)
                    .toggleStyle(.switch)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Grid(horizontalSpacing: 12, verticalSpacing: 10) {
                    GridRow {
                        Text("Opacity").gridColumnAlignment(.leading)
                        Slider(value: $widget.opacity, in: 0...1).accessibilityLabel("Background opacity")
                        Text(widget.opacity, format: .percent.precision(.fractionLength(0)))
                            .gridColumnAlignment(.trailing)
                    }
                    GridRow {
                        Text("Corners")
                        Slider(value: $widget.radius, in: 0...40).accessibilityLabel("Corner radius")
                        Text("\(Int(widget.radius)) pt").frame(width: 46, alignment: .trailing)
                    }
                }
                .monospacedDigit()
            }
            .padding(8)
        }
    }
}
