import Foundation

public enum TwitchStatus: Sendable {
    case connecting, connected, reconnecting
    /// Twitch accepted the connection but never confirmed joining the channel.
    case channelNotFound
}

/// Reads a channel's public chat without an account, and reconnects whenever the connection drops.
@MainActor
public final class TwitchChat {
    private static let server = URL(string: "wss://irc-ws.chat.twitch.tv:443")!
    private static let session = URLSession(configuration: .ephemeral)
    private static let joinLimit = Duration.seconds(10)
    private static let pingInterval = Duration.seconds(30)
    private static let silenceLimit = Duration.seconds(75)

    private let channel: TwitchChannel
    private let url: URL
    private let report: (TwitchStatus) -> Void
    private let receive: (TwitchEvent) -> Void
    private var hasJoined = false
    private var lastReceived = ContinuousClock.now

    public init(
        channel: TwitchChannel,
        url: URL? = nil,
        report: @escaping (TwitchStatus) -> Void,
        receive: @escaping (TwitchEvent) -> Void
    ) {
        self.channel = channel
        self.url = url ?? Self.server
        self.report = report
        self.receive = receive
    }

    /// Runs until its task is cancelled.
    public func run() async {
        report(.connecting)
        var delay = 1
        while !Task.isCancelled {
            await listen()
            guard !Task.isCancelled else { return }
            report(.reconnecting)
            delay = hasJoined ? 1 : min(delay * 2, 30)
            try? await Task.sleep(for: .seconds(delay))
        }
    }

    /// Returns when the connection ends for any reason.
    private func listen() async {
        let socket = Self.session.webSocketTask(with: url)
        hasJoined = false
        lastReceived = .now
        let watch = Task { try await keepAlive(socket) }
        defer {
            watch.cancel()
            socket.cancel(with: .goingAway, reason: nil)
        }
        await withTaskCancellationHandler {
            socket.resume()
            do {
                for line in [
                    "CAP REQ :twitch.tv/tags twitch.tv/commands",
                    "NICK justinfan\(Int.random(in: 10_000...99_999))",
                    "JOIN #\(channel.name)"
                ] {
                    try await socket.send(.string(line))
                }
                while true {
                    guard case .string(let text) = try await socket.receive() else { continue }
                    lastReceived = .now
                    for line in text.split(separator: "\r\n" as Character) {
                        guard let message = IRCMessage(line) else { continue }
                        if message.command == "RECONNECT" { return }
                        try await handle(message, on: socket)
                    }
                }
            } catch {}
        } onCancel: {
            socket.cancel(with: .goingAway, reason: nil)
        }
    }

    private func handle(_ message: IRCMessage, on socket: URLSessionWebSocketTask) async throws {
        switch message.command {
        case "PING":
            try await socket.send(.string("PONG :\(message.parameters.first ?? "")"))
        case "JOIN":
            hasJoined = true
            report(.connected)
        default:
            if let event = TwitchEvent(message) { receive(event) }
        }
    }

    // NOTE: A lost network can leave the socket open without an error, so silence after a ping counts as a dropped connection.
    private func keepAlive(_ socket: URLSessionWebSocketTask) async throws {
        try await Task.sleep(for: Self.joinLimit)
        if !hasJoined { report(.channelNotFound) }
        while true {
            try await Task.sleep(for: Self.pingInterval)
            if ContinuousClock.now - lastReceived > Self.silenceLimit { return socket.cancel(with: .goingAway, reason: nil) }
            try? await socket.send(.string("PING :stream-widget"))
        }
    }
}
