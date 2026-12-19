import SwiftUI
import StreamServer

struct Dashboard: View {
    let model: DashboardModel
    let widget: WidgetController

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ServerPanel(model: model)
            History(model: model)
            AppearancePanel(model: model, widget: widget)
        }
        .padding(24)
        .frame(minWidth: 510, minHeight: 520)
    }
}

private struct ServerPanel: View {
    let model: DashboardModel

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 10) {
                Image(systemName: "server.rack")
                    .font(.title)
                    .foregroundStyle(.teal)
                Text("Stream Widget").font(.title2.bold())
                Spacer()
                Circle()
                    .fill(model.state == .listening ? Color.green : .orange)
                    .frame(width: 8, height: 8)
                Text(model.state.rawValue).font(.headline)
                Button(model.state == .listening ? "Stop Server" : "Start Server") {
                    if model.state == .listening { model.stop() } else { model.start() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.state == .starting || model.state == .stopping)
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(StreamServer.endpoint)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                        Spacer()
                        SettingsLink {
                            Label("Client Access", systemImage: "person.badge.key")
                        }
                    }
                    Divider()
                    HStack {
                        Text("Sessions (\(model.clients.count))").font(.headline)
                        Text(model.clients.isEmpty ? "No active sessions" : model.clients.joined(separator: ", "))
                            .lineLimit(1)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(8)
            }
            if let error = model.errorMessage {
                Text(error).font(.callout).foregroundStyle(.red).textSelection(.enabled)
            }
        }
    }
}

private struct History: View {
    let model: DashboardModel

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Label("Milestones", systemImage: "text.justify.leading")
                    .font(.headline)
                Spacer()
                Button("Clear") { model.clear() }
                    .disabled(model.entries.isEmpty)
                    .help("Clear the dashboard and captured widget.")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(model.entries) { entry in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(entry.timestamp, style: .time)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                            Text(entry.message).textSelection(.enabled)
                        }
                    }
                }
                .padding()
            }
            .defaultScrollAnchor(.bottom)
            .overlay {
                if model.entries.isEmpty {
                    ContentUnavailableView("No milestones yet", systemImage: "terminal",
                        description: Text("Call log_event to publish to the widget."))
                }
            }
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
        }
    }
}

private struct AppearancePanel: View {
    @Bindable var model: DashboardModel
    let widget: WidgetController

    var body: some View {
        GroupBox {
            VStack(spacing: 12) {
                HStack {
                    Text(WidgetController.title).font(.headline)
                    Spacer()
                    Button("Show Widget") { widget.show(model: model) }
                    Button("Hide") { widget.hide() }.disabled(!widget.visible)
                }
                Grid(horizontalSpacing: 12, verticalSpacing: 10) {
                    GridRow {
                        Text("Opacity").gridColumnAlignment(.leading)
                        Slider(value: $model.opacity, in: 0...1).accessibilityLabel("Background opacity")
                        Text(model.opacity, format: .percent.precision(.fractionLength(0)))
                            .gridColumnAlignment(.trailing)
                    }
                    GridRow {
                        Text("Corners")
                        Slider(value: $model.radius, in: 0...40).accessibilityLabel("Corner radius")
                        Text("\(Int(model.radius)) pt").frame(width: 46, alignment: .trailing)
                    }
                }
                .monospacedDigit()
            }
            .padding(8)
        }
    }
}
