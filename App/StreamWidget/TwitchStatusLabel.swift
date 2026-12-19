import StreamTwitch
import SwiftUI

struct TwitchStatusLabel: View {
    let twitch: TwitchModel

    private var summary: (text: LocalizedStringKey, color: Color) {
        guard let channel = twitch.channel?.name else { return ("No Twitch channel", .secondary) }
        return switch twitch.status {
        case .connecting: ("Connecting to twitch.tv/\(channel)…", .orange)
        case .connected: ("Connected to twitch.tv/\(channel)", .green)
        case .reconnecting: ("Reconnecting to twitch.tv/\(channel)…", .orange)
        case .channelNotFound: ("Twitch can’t find \(channel)", .red)
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(summary.color).frame(width: 8, height: 8)
            Text(summary.text)
        }
    }
}
