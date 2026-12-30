import Foundation
import Observation
import StreamEvents
import StreamSpeech
import StreamTwitch

/// Has Howl read the Twitch activity that the streamer chose.
@MainActor
@Observable
final class SpeechModel {
    enum PictureError: LocalizedError {
        case unreadable

        var errorDescription: String? { "That file isn’t an image Stream Widget can read." }
    }

    private static let isOnKey = "ReadsAloud"
    private static let rulesKey = "SpeechRules"
    private static let voicePatternKey = "SpeechVoicePattern"
    private static let nicknamesKey = "SpeechVoiceNicknames"
    private static let showsPicturesKey = "SpeechShowsPictures"
    private static let pictureKey = "SpeechPicture"
    /// Gives moderators and Twitch time to remove a message before it's heard.
    static let moderationTime = 3

    var isOn = UserDefaults.standard.bool(forKey: isOnKey) {
        didSet {
            UserDefaults.standard.set(isOn, forKey: Self.isOnKey)
            if isOn { howl.start() } else { turnOff() }
        }
    }
    var showsPictures = UserDefaults.standard.object(forKey: showsPicturesKey) as? Bool ?? true {
        didSet { UserDefaults.standard.set(showsPictures, forKey: Self.showsPicturesKey) }
    }
    private(set) var rules = savedRules() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(rules), forKey: Self.rulesKey) }
    }
    /// What viewers write to choose a voice, with a placeholder for its name.
    var voicePattern = UserDefaults.standard.string(forKey: voicePatternKey) ?? VoiceCommand.standardPattern {
        didSet { UserDefaults.standard.set(voicePattern, forKey: Self.voicePatternKey) }
    }
    private(set) var nicknames = savedNicknames() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(nicknames), forKey: Self.nicknamesKey) }
    }
    var voiceCommand: VoiceCommand { VoiceCommand(pattern: voicePattern, nicknames: nicknames, voices: howl.voices) }
    /// Shown when there's no picture of the viewer.
    private(set) var standInPicture = UserDefaults.standard.data(forKey: pictureKey) {
        didSet { UserDefaults.standard.set(standInPicture, forKey: Self.pictureKey) }
    }
    let howl = HowlConnection()
    @ObservationIgnored private let account: TwitchAccount
    @ObservationIgnored private let outbox: SpeechOutbox
    @ObservationIgnored private let pictures = NSCache<NSString, NSData>()

    init(account: TwitchAccount) {
        self.account = account
        outbox = SpeechOutbox(delay: .seconds(Self.moderationTime)) { [howl] in await howl.cancel($0) }
        pictures.countLimit = 200
    }

    func start() {
        if isOn { howl.start() }
    }

    /// Adds a rule, or replaces the one with the same ID.
    func save(_ rule: SpeechRule) {
        if let index = rules.firstIndex(where: { $0.id == rule.id }) {
            rules[index] = rule
        } else {
            rules.append(rule)
        }
    }

    func remove(_ id: SpeechRule.ID) {
        rules.removeAll { $0.id == id }
    }

    /// Adds a nickname, or replaces the one with the same ID.
    func save(_ nickname: VoiceNickname) {
        if let index = nicknames.firstIndex(where: { $0.id == nickname.id }) {
            nicknames[index] = nickname
        } else {
            nicknames.append(nickname)
        }
    }

    func removeNickname(_ id: VoiceNickname.ID) {
        nicknames.removeAll { $0.id == id }
    }

    func chooseStandInPicture(_ url: URL) throws {
        guard let picture = ViewerPicture.prepared(from: try Data(contentsOf: url)) else { throw PictureError.unreadable }
        standInPicture = picture
    }

    func removeStandInPicture() {
        standInPicture = nil
    }

    /// Reads an event aloud if there's a rule for it.
    func handle(_ event: StreamEvent) {
        guard isOn, howl.status == .connected else { return }
        let command = voiceCommand
        guard let rule = rules.best(for: event, leavingOut: command) else { return }
        let message = SpokenMessage(event, for: rule.trigger, leavingOut: command)
        let voice = rule.voice(for: event, using: command)
        let viewer = showsPictures ? event.details.userID : nil
        if let viewer { Task { await loadPicture(of: viewer) } }
        outbox.add(event.id) { [weak self] in
            guard let self else { return }
            let picture = viewer.flatMap(picture) ?? standInPicture
            await howl.play(message, id: event.id, voice: voice, picture: picture)
        }
    }

    /// Plays a made-up message for a rule right away.
    func test(_ rule: SpeechRule) {
        let event = StreamEvent.sample(for: rule)
        Task { await howl.play(SpokenMessage(event, for: rule.trigger), id: event.id, voice: rule.voice, picture: standInPicture) }
    }

    /// Keeps events that were removed from being heard, even if Howl has started reading them.
    func withdraw(_ ids: Set<StreamEvent.ID>) {
        Task { await outbox.withdraw(ids) }
    }

    func withdrawAll() {
        Task { await outbox.withdrawAll() }
    }

    private func turnOff() {
        Task {
            await outbox.withdrawAll()
            if !isOn { howl.stop() }
        }
    }

    private func picture(of viewer: String) -> Data? { pictures.object(forKey: viewer as NSString) as Data? }

    private func loadPicture(of viewer: String) async {
        guard picture(of: viewer) == nil, let url = try? await account.picture(ofUser: viewer), url.scheme == "https",
              let (data, _) = try? await URLSession.shared.data(from: url),
              let picture = await Self.prepare(data) else { return }
        pictures.setObject(picture as NSData, forKey: viewer as NSString)
    }

    @concurrent
    private static func prepare(_ data: Data) async -> Data? { ViewerPicture.prepared(from: data) }

    private static func savedRules() -> [SpeechRule] {
        UserDefaults.standard.data(forKey: rulesKey).flatMap { try? JSONDecoder().decode([SpeechRule].self, from: $0) } ?? SpeechRule.standard
    }

    private static func savedNicknames() -> [VoiceNickname] {
        UserDefaults.standard.data(forKey: nicknamesKey).flatMap { try? JSONDecoder().decode([VoiceNickname].self, from: $0) } ?? []
    }
}

private extension StreamEvent {
    static func sample(for rule: SpeechRule) -> StreamEvent {
        func event(_ kind: Kind, from viewer: String? = "pixelpilot", highlighted: Bool = false, _ message: String, amount: Decimal? = nil, words: String? = nil) -> StreamEvent {
            StreamEvent(
                sessionID: UUID(), source: .twitch, author: viewer, kind: kind, chat: kind == .chat ? ChatDetails(isHighlighted: highlighted) : nil,
                details: EventDetails(amount: amount, words: words), message: message
            )
        }
        let amount = rule.comparison == .any ? nil : rule.amount
        return switch rule.trigger {
        case .highlightedMessage: event(.chat, highlighted: true, "can you show how the window handling works?")
        case .subscriberMessage: event(.chat, "that layout looks so clean")
        case .cheer: event(.cheer, "", amount: amount ?? 100, words: "keep it up!")
        case .powerUp: event(.powerUp, "pixelpilot used On-Screen Celebration for \((amount ?? 50).formatted()) bits", amount: amount)
        case .charity: event(.charity, "pixelpilot donated \((amount ?? 5).formatted(.currency(code: "USD"))) to the local food bank", amount: amount)
        case .resub: event(.subscription, "", amount: amount ?? 6, words: "Great stream, keep it up!")
        case .newSub: event(.subscription, "")
        case .giftedSubs: event(.giftedSubscription, "", amount: amount ?? 5)
        case .raid: event(.raid, "", amount: amount ?? 42)
        case .reward: event(.reward, "pixelpilot redeemed \(rule.reward.isEmpty ? "Pick the next song" : rule.reward)", words: "something with a lot of synths")
        case .follow: event(.follow, "")
        case .hypeTrain: event(.hypeTrain, from: nil, "A hype train has started!")
        case .goal: event(.goal, from: nil, "Goal reached: 100 followers")
        case .poll: event(.poll, from: nil, "Poll “Tabs or spaces?”: Tabs won with 12 votes")
        case .prediction: event(.prediction, from: nil, "Prediction “Will the tests pass?”: Yes won")
        }
    }
}
