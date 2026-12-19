import StreamTwitch
import SwiftUI

struct TwitchSettings: View {
    let twitch: TwitchModel
    @State private var draft = ""

    private var entered: TwitchChannel? { TwitchChannel(draft) }

    var body: some View {
        Section("Twitch") {
            LabeledContent("Channel") {
                TextField("Channel", text: $draft, prompt: Text("Channel name"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 220)
                    .onSubmit(connect)
                Button("Connect", action: connect)
                    .disabled(entered == nil || entered == twitch.channel)
            }
            if twitch.channel != nil {
                LabeledContent {
                    Button("Disconnect") {
                        twitch.disconnect()
                        draft = ""
                    }
                } label: {
                    TwitchStatusLabel(twitch: twitch)
                }
            }
            Text("Chat, subs, gifted subs, raids and cheers show in the community pane during a session. No Twitch login needed.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .onAppear { draft = twitch.channel?.name ?? "" }
    }

    private func connect() {
        guard let entered else { return }
        draft = entered.name
        if entered != twitch.channel { twitch.connect(to: entered) }
    }
}
