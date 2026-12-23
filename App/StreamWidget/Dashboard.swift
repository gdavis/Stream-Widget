import StreamEvents
import LocalMCP
import SwiftUI

struct Dashboard: View {
    let runtime: Runtime
    @Binding var section: AppSection

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SessionPanel(runtime: runtime)
            TwitchPanel(twitch: runtime.twitch, section: $section)
            ConfettiPanel(widget: runtime.widget)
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
    let server: LocalServer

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
                    Text(server.configuration.endpoint)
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

private struct ConfettiPanel: View {
    @Bindable var widget: WidgetController

    var body: some View {
        GroupBox {
            HStack {
                Label("Confetti for subs, gifted subs, cheers and donations", systemImage: "party.popper").font(.headline)
                Spacer()
                Toggle("Confetti", isOn: $widget.showsConfetti)
                    .labelsHidden()
                    .toggleStyle(.switch)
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
                    Button(twitch.channel == nil ? "Set Up…" : "Open Integrations") { section = .integrations }
                }
            }
            .padding(8)
        }
    }
}
