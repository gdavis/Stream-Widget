import Foundation

/// Receives what Twitch only tells a channel's own account, and reconnects whenever the connection drops.
@MainActor
public final class TwitchActivity {
    private struct Message: Decodable {
        struct Metadata: Decodable {
            let messageId: String
            let messageType: String
            let subscriptionType: String?
        }

        struct Payload: Decodable {
            struct Session: Decodable {
                let id: String
                let reconnectUrl: URL?
            }

            let session: Session?
        }

        let metadata: Metadata
        let payload: Payload
    }

    private static let keepalive = 30
    private static let silenceLimit = Duration.seconds(45)
    private static let server = URL(string: "wss://eventsub.wss.twitch.tv/ws?keepalive_timeout_seconds=\(keepalive)")!
    private static let session = URLSession(configuration: .ephemeral)

    private let account: TwitchAccount
    private let user: TwitchUser
    private let url: URL
    private let report: (TwitchStatus) -> Void
    private let refused: ([TwitchTopic]) -> Void
    private let receive: (TwitchEvent) -> Void
    private var socket: URLSessionWebSocketTask?
    private var hasConnected = false
    private var lastReceived = ContinuousClock.now
    private var seen: Set<String> = []

    /// - Parameter refused: Called after each connection with the topics Twitch won't send for this channel.
    public init(
        account: TwitchAccount,
        user: TwitchUser,
        url: URL? = nil,
        report: @escaping (TwitchStatus) -> Void,
        refused: @escaping ([TwitchTopic]) -> Void,
        receive: @escaping (TwitchEvent) -> Void
    ) {
        self.account = account
        self.user = user
        self.url = url ?? Self.server
        self.report = report
        self.refused = refused
        self.receive = receive
    }

    /// Runs until its task is cancelled.
    public func run() async {
        await stayConnected(report: report) {
            await withTaskCancellationHandler {
                await listen()
            } onCancel: {
                Task { @MainActor in self.socket?.cancel(with: .goingAway, reason: nil) }
            }
        }
    }

    private func listen() async -> Bool {
        hasConnected = false
        lastReceived = .now
        let watch = Task { try await watchForSilence() }
        defer {
            watch.cancel()
            socket?.cancel(with: .goingAway, reason: nil)
        }
        do {
            var current = open(url)
            socket = current
            guard let session = try await welcome(on: current) else { return false }
            try await subscribe(on: session)
            hasConnected = true
            report(.connected)

            while !Task.isCancelled {
                guard let (message, data) = try await next(on: current) else { continue }
                switch message.metadata.messageType {
                case "session_reconnect":
                    guard let url = message.payload.session?.reconnectUrl else { return hasConnected }
                    current = try await move(from: current, to: url)
                case "revocation":
                    // subscribing again shows whether the login itself stopped working
                    return hasConnected
                default:
                    handle(message, data)
                }
            }
        } catch {}
        return hasConnected
    }

    private func open(_ url: URL) -> URLSessionWebSocketTask {
        let socket = Self.session.webSocketTask(with: url)
        socket.resume()
        return socket
    }

    private func next(on socket: URLSessionWebSocketTask) async throws -> (Message, Data)? {
        guard case .string(let text) = try await socket.receive() else { return nil }
        lastReceived = .now
        let data = Data(text.utf8)
        return (try TwitchAPI.decode(data), data)
    }

    private func welcome(on socket: URLSessionWebSocketTask) async throws -> String? {
        guard let (message, _) = try await next(on: socket), message.metadata.messageType == "session_welcome" else { return nil }
        return message.payload.session?.id
    }

    /// Twitch keeps sending on the old connection until the new one is ready, so both are read during the move.
    private func move(from old: URLSessionWebSocketTask, to url: URL) async throws -> URLSessionWebSocketTask {
        let new = open(url)
        socket = new
        let leftovers = Task {
            while let (message, data) = try await next(on: old) { handle(message, data) }
        }
        defer {
            leftovers.cancel()
            old.cancel(with: .goingAway, reason: nil)
        }
        guard try await welcome(on: new) != nil else { throw URLError(.badServerResponse) }
        return new
    }

    private func handle(_ message: Message, _ data: Data) {
        guard message.metadata.messageType == "notification", seen.insert(message.metadata.messageId).inserted,
              let topic = message.metadata.subscriptionType.flatMap(TwitchTopic.init) else { return }
        // one notice in an unexpected format shouldn't end the connection
        guard let post = try? TwitchEvent.Post(topic, messageID: message.metadata.messageId, data: data) else { return }
        receive(.posted(post))
    }

    private func subscribe(on session: String) async throws {
        var declined: [TwitchTopic] = []
        for topic in TwitchTopic.allCases {
            do {
                try await account.authorized { api, token in
                    try await api.subscribe(to: topic, for: user, socket: session, accessToken: token)
                }
            } catch let error as TwitchError where [400, 403].contains(error.status) {
                declined.append(topic)
            }
        }
        refused(declined)
    }

    // NOTE: A lost network can leave the socket open without an error. Twitch promises a message at least every `keepalive` seconds.
    private func watchForSilence() async throws {
        while true {
            try await Task.sleep(for: .seconds(5))
            if ContinuousClock.now - lastReceived > Self.silenceLimit { socket?.cancel(with: .goingAway, reason: nil) }
        }
    }
}
