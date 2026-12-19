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
    private(set) var activityStatus = TwitchStatus.connecting
    /// What Twitch won't send for this channel, such as polls on a channel that can't run them.
    private(set) var refused: [TwitchTopic] = []
    let account: TwitchAccount
    @ObservationIgnored private let publisher: TwitchPublisher
    @ObservationIgnored private let images: ChatImages
    @ObservationIgnored private var chatTask: Task<Void, Never>?
    @ObservationIgnored private var activityTask: Task<Void, Never>?

    /// Whether the signed-in account is the one whose channel is showing. Twitch only shares activity with the channel's own account.
    var ownsChannel: Bool { account.user != nil && account.user?.name == channel?.name }

    init(events: EventManager, images: ChatImages, account: TwitchAccount = TwitchAccount(store: KeychainLoginStore())) {
        publisher = TwitchPublisher(events: events)
        self.images = images
        self.account = account
        account.onChange = { [weak self] in self?.accountChanged() }
    }

    func start() {
        followChat()
        account.restore()
    }

    func connect(to channel: TwitchChannel) {
        self.channel = channel
        UserDefaults.standard.set(channel.name, forKey: Self.channelKey)
        followChat()
        followActivity()
    }

    func disconnect() {
        channel = nil
        UserDefaults.standard.removeObject(forKey: Self.channelKey)
        followChat()
        followActivity()
    }

    private func accountChanged() {
        if channel == nil, let own = account.user.flatMap({ TwitchChannel($0.name) }) {
            connect(to: own)
        } else {
            followActivity()
        }
    }

    private func followChat() {
        chatTask?.cancel()
        guard let channel else { return }
        let chat = TwitchChat(channel: channel) { [weak self] status in
            guard self?.channel == channel else { return }
            self?.status = status
        } receive: { [publisher] event in
            publisher.handle(event)
        }
        status = .connecting
        chatTask = Task { await chat.run() }
    }

    private func followActivity() {
        activityTask?.cancel()
        refused = []
        guard ownsChannel, let user = account.user else {
            images.badges = [:]
            return
        }
        let activity = TwitchActivity(account: account, user: user) { [weak self] status in
            guard self?.account.user == user else { return }
            self?.activityStatus = status
            if status == .connected { self?.loadBadges() }
        } refused: { [weak self] topics in
            self?.refused = topics
        } receive: { [publisher] event in
            publisher.handle(event)
        }
        activityStatus = .connecting
        activityTask = Task { await activity.run() }
    }

    private func loadBadges() {
        guard images.badges.isEmpty else { return }
        Task {
            guard let badges = try? await account.badges(), ownsChannel else { return }
            images.badges = badges
        }
    }
}
