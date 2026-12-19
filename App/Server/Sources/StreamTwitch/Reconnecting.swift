public enum TwitchStatus: Sendable {
    case connecting, connected, reconnecting
    /// Twitch accepted the connection but never confirmed joining the channel.
    case channelNotFound
}

/// Keeps a connection open until its task is cancelled, waiting longer after each attempt that never connects.
/// - Parameter listen: Returns when the connection ends, with whether it had connected.
@MainActor
func stayConnected(report: (TwitchStatus) -> Void, listen: () async -> Bool) async {
    report(.connecting)
    var delay = 1
    while !Task.isCancelled {
        let hadConnected = await listen()
        guard !Task.isCancelled else { return }
        report(.reconnecting)
        delay = hadConnected ? 1 : min(delay * 2, 30)
        try? await Task.sleep(for: .seconds(delay))
    }
}
