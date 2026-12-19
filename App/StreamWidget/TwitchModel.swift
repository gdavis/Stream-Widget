import Foundation
import Observation
import StreamEvents
import StreamTwitch

@MainActor
@Observable
final class TwitchModel {
    private static let channelKey = "TwitchChannel"
    private(set) var channel = UserDefaults.standard.string(forKey: channelKey).flatMap(TwitchChannel.init)
    private(set) var status = TwitchStatus.connecting
    @ObservationIgnored private let publisher: TwitchPublisher
    @ObservationIgnored private var task: Task<Void, Never>?

    init(events: EventManager) {
        publisher = TwitchPublisher(events: events)
    }

    func start() {
        task?.cancel()
        guard let channel else { return }
        let chat = TwitchChat(channel: channel) { [weak self] status in
            guard self?.channel == channel else { return }
            self?.status = status
        } receive: { [publisher] event in
            publisher.handle(event)
        }
        status = .connecting
        task = Task { await chat.run() }
    }

    func connect(to channel: TwitchChannel) {
        self.channel = channel
        UserDefaults.standard.set(channel.name, forKey: Self.channelKey)
        start()
    }

    func disconnect() {
        task?.cancel()
        task = nil
        channel = nil
        UserDefaults.standard.removeObject(forKey: Self.channelKey)
    }
}
