import StreamEvents
import SwiftUI

struct SimulatorPage: View {
    let runtime: Runtime

    var body: some View {
        @Bindable var simulator = runtime.simulator
        Form {
            Section {
                LabeledContent {
                    if runtime.events.isTesting {
                        Button("End Test") { runtime.endSession() }
                    }
                } label: {
                    Text(status)
                    Text("Samples show in the widget, marked TEST. They’re never saved to history, and agents can’t publish during a test.")
                }
            }
            Group {
                Section("Steady Stream") {
                    Picker("Send a community message every", selection: $simulator.interval) {
                        ForEach([1, 2, 5, 10], id: \.self) { Text(Duration.seconds($0), format: .units(allowed: [.seconds], width: .wide)) }
                    }
                    LabeledContent {
                        if simulator.isStreaming {
                            Button("Stop", systemImage: "pause.fill") { simulator.stopStreaming() }
                        } else {
                            Button("Start", systemImage: "play.fill") { simulator.startStreaming() }
                        }
                    } label: {
                        Text("Fast chat beside slower project work")
                        Text("One project message for every \(Simulator.chatPerMilestone) community messages.")
                    }
                }
                Section("Notifications") {
                    Toggle(isOn: $simulator.postsNotifications) {
                        Text("Post local notifications")
                        Text("Failed tasks and the attention sample post a silent banner. Off unless you turn it on here.")
                    }
                    LabeledContent {
                        Button("Send") { simulator.sendAttention() }.disabled(!simulator.postsNotifications)
                    } label: {
                        Label {
                            Text("Agent needs attention")
                        } icon: {
                            Image(systemName: "bell.fill").foregroundStyle(.orange)
                        }
                    }
                }
                SampleSection(title: "Project", choices: Simulator.projectChoices, send: simulator.send)
                SampleSection(title: "Community", choices: Simulator.communityChoices, send: simulator.send)
            }
            .disabled(runtime.events.isLive)
        }
        .formStyle(.grouped)
    }

    private var status: String {
        if runtime.events.isLive { return "End your session to run a test" }
        return runtime.events.isTesting ? "Test running" : "No test running"
    }
}

private struct SampleSection: View {
    let title: String
    let choices: [Simulator.Choice]
    let send: (Simulator.Choice) -> Void

    var body: some View {
        Section(title) {
            ForEach(choices, id: \.self) { choice in
                LabeledContent {
                    Button("Send") { send(choice) }
                } label: {
                    Label {
                        Text(choice.name)
                    } icon: {
                        Image(systemName: choice.style.icon).foregroundStyle(choice.style.color)
                    }
                }
            }
        }
    }
}
