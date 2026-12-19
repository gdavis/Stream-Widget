import StreamEvents
import StreamServer
import SwiftUI

struct Dashboard: View {
    let runtime: Runtime
    @Binding var section: AppSection

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SessionPanel(runtime: runtime)
            WidgetPanel(widget: runtime.widget)
            TwitchPanel(twitch: runtime.twitch, section: $section)
            ServerPanel(server: runtime.server)
            MilestonePanel(events: runtime.events)
        }
        .padding(20)
    }
}

private struct SessionPanel: View {
    let runtime: Runtime

    var body: some View {
        HStack(spacing: 10) {
            if let current = runtime.events.session {
                Label(current.isSimulated ? "Test Running" : "Session Running", systemImage: current.isSimulated ? "testtube.2" : "record.circle.fill")
                    .font(.title2.bold())
                Text(current.startedAt, style: .timer)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Spacer()
                Button(current.isSimulated ? "End Test" : "End Session") { runtime.endSession() }
            } else {
                Label("No Session Running", systemImage: "record.circle")
                    .font(.title2.bold())
                Spacer()
            }
            if !runtime.events.isLive {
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

private struct TwitchPanel: View {
    let twitch: TwitchModel
    @Binding var section: AppSection

    private var needsSettings: Bool {
        twitch.channel == nil || twitch.status == .channelNotFound || twitch.account.state == .expired
    }

    var body: some View {
        GroupBox {
            HStack {
                TwitchStatusLabel(twitch: twitch).font(.headline)
                if twitch.account.state == .expired {
                    Text("Login expired").foregroundStyle(.orange)
                }
                Spacer()
                if needsSettings {
                    Button(twitch.channel == nil ? "Set Up…" : "Open Settings") { section = .settings }
                }
            }
            .padding(8)
        }
    }
}

private struct WidgetPanel: View {
    let widget: WidgetController

    var body: some View {
        GroupBox {
            HStack {
                Label(widget.visible ? "Widget is showing" : "Widget is hidden", systemImage: widget.visible ? "eye" : "eye.slash")
                    .font(.headline)
                Spacer()
                Button("Show Widget") { widget.show() }
                    .help("Show the widget in front of other windows")
                Button("Hide Widget") { widget.hide() }
                    .disabled(!widget.visible)
            }
            .padding(8)
        }
    }
}
