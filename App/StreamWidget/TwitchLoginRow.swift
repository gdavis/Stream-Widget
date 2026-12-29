import StreamTwitch
import SwiftUI

struct TwitchLoginRow: View {
    let twitch: TwitchModel
    @Environment(\.openURL) private var openURL

    private var account: TwitchAccount { twitch.account }

    var body: some View {
        switch account.state {
        case .signedOut:
            SignInPrompt(title: "Not signed in", action: signIn)
        case .expired:
            SignInPrompt(title: "Your Twitch login expired. Chat still works.", action: signIn)
        case .waitingForApproval(let url):
            LabeledContent {
                Button("Open Again") { openURL(url) }
                Button("Cancel") { account.cancelSignIn() }
            } label: {
                Text("Waiting for you to approve in your browser…")
                Text("Streaming? Keep that browser window hidden until this says you’re signed in.")
            }
        case .signedIn(let user):
            LabeledContent {
                Button("Sign Out") { account.signOut() }
            } label: {
                Text("Signed in as \(user.name)")
                if !twitch.ownsChannel {
                    Text("Connect to your own channel to get follows and other activity.").foregroundStyle(.orange)
                } else if twitch.activityStatus != .connected {
                    Text("Connecting to your channel’s activity…")
                } else if !twitch.refused.isEmpty {
                    Text("Twitch isn’t sending these for your channel: \(refused)")
                }
            }
        }
        if let message = account.errorMessage {
            Text(message).foregroundStyle(.red)
        }
    }

    private var refused: String {
        var names: [String] = []
        for topic in twitch.refused where !names.contains(topic.name) { names.append(topic.name) }
        return names.formatted(.list(type: .and))
    }

    private func signIn() {
        account.signIn { openURL($0) }
    }
}

private struct SignInPrompt: View {
    let title: String
    let action: () -> Void

    var body: some View {
        LabeledContent {
            Button("Sign in with Twitch", action: action)
        } label: {
            Text(title)
            Text("Optional. Adds follows, channel points, Power-ups, hype trains, charity donations, goals, polls, predictions, badges and viewers’ pictures. Streaming? Hide your browser first.")
        }
    }
}

private extension TwitchTopic {
    var name: String {
        switch self {
        case .follow: String(localized: "follows")
        case .reward, .automaticReward: String(localized: "channel points")
        case .bits: String(localized: "Power-ups")
        case .hypeTrainStart, .hypeTrainEnd: String(localized: "hype trains")
        case .charity: String(localized: "charity donations")
        case .goal: String(localized: "goals")
        case .poll: String(localized: "polls")
        case .prediction: String(localized: "predictions")
        }
    }
}
