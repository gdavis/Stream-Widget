import Foundation
import StreamEvents

/// A type of Twitch activity that the streamer wants read aloud, and in what voice.
public struct SpeechRule: Codable, Hashable, Identifiable, Sendable {
    public enum Trigger: String, Codable, CaseIterable, Sendable {
        case highlightedMessage, subscriberMessage, cheer, powerUp, charity, resub, newSub, giftedSubs, raid, reward
        case follow, hypeTrain, goal, poll, prediction

        /// What the amount counts, or nothing for activity without one.
        public var unit: String? {
            switch self {
            case .cheer, .powerUp: "bits"
            case .charity: "in the charity’s currency"
            case .resub: "months"
            case .giftedSubs: "subs"
            case .raid: "viewers"
            case .reward: "points"
            case .highlightedMessage, .subscriberMessage, .newSub, .follow, .hypeTrain, .goal, .poll, .prediction: nil
            }
        }

        /// Whether the viewer can add a message, but doesn't have to.
        public var hasOptionalMessage: Bool { [.cheer, .resub, .reward].contains(self) }

        public var usuallyLetsViewersChooseVoice: Bool { self == .cheer }

        var isChat: Bool { self == .highlightedMessage || self == .subscriberMessage }

        /// Whether there can be something that the viewer wrote.
        public var canHaveMessage: Bool { isChat || hasOptionalMessage }

        func includes(_ event: StreamEvent) -> Bool {
            guard event.source == .twitch else { return false }
            return switch self {
            case .highlightedMessage: event.kind == .chat && event.chat?.isHighlighted == true
            case .subscriberMessage: event.kind == .chat && event.chat?.isFromSubscriber == true
            case .cheer: event.kind == .cheer
            case .powerUp: event.kind == .powerUp
            case .charity: event.kind == .charity
            case .resub: event.kind == .subscription && event.details.amount != nil
            case .newSub: event.kind == .subscription && event.details.amount == nil
            case .giftedSubs: event.kind == .giftedSubscription
            case .raid: event.kind == .raid
            case .reward: event.kind == .reward
            case .follow: event.kind == .follow
            case .hypeTrain: event.kind == .hypeTrain
            case .goal: event.kind == .goal
            case .poll: event.kind == .poll
            case .prediction: event.kind == .prediction
            }
        }
    }

    public enum Comparison: String, Codable, CaseIterable, Sendable {
        case any, atLeast, exactly
    }

    public var id = UUID()
    public var isOn = true
    public var trigger: Trigger
    public var comparison = Comparison.any
    public var amount: Decimal = 1
    /// The title of the only reward to read, or empty for all of them.
    public var reward = ""
    /// Whether to skip activity that the viewer added no message to.
    public var needsMessage = false
    /// The ID of one of Howl's voices, or nothing for the one chosen in Howl.
    public var voice: String?
    /// Whether a voice command in the message replaces the rule's own voice.
    public var viewersChooseVoice: Bool

    /// - Parameter viewersChooseVoice: Leave it out for the trigger's usual setting.
    public init(
        trigger: Trigger, comparison: Comparison = .any, amount: Decimal = 1, reward: String = "", needsMessage: Bool = false, voice: String? = nil,
        viewersChooseVoice: Bool? = nil
    ) {
        self.trigger = trigger
        self.comparison = comparison
        self.amount = amount
        self.reward = reward
        self.needsMessage = needsMessage
        self.voice = voice
        self.viewersChooseVoice = viewersChooseVoice ?? trigger.usuallyLetsViewersChooseVoice
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        isOn = try values.decode(Bool.self, forKey: .isOn)
        trigger = try values.decode(Trigger.self, forKey: .trigger)
        comparison = try values.decode(Comparison.self, forKey: .comparison)
        amount = try values.decode(Decimal.self, forKey: .amount)
        reward = try values.decode(String.self, forKey: .reward)
        needsMessage = try values.decode(Bool.self, forKey: .needsMessage)
        voice = try values.decodeIfPresent(String.self, forKey: .voice)
        // missing from rules that were saved before there were voice commands
        viewersChooseVoice = try values.decodeIfPresent(Bool.self, forKey: .viewersChooseVoice) ?? trigger.usuallyLetsViewersChooseVoice
    }

    /// What's read until the streamer changes it.
    public static let standard = [
        SpeechRule(trigger: .highlightedMessage),
        SpeechRule(trigger: .cheer, comparison: .atLeast, amount: 100),
        SpeechRule(trigger: .resub, needsMessage: true)
    ]

    /// The voice to read an event in, or nothing for the one chosen in Howl.
    public func voice(for event: StreamEvent, using command: VoiceCommand) -> String? {
        guard viewersChooseVoice, let written = event.writtenWords else { return voice }
        return command.applied(to: written).voice ?? voice
    }

    func matches(_ event: StreamEvent, leavingOut command: VoiceCommand) -> Bool {
        guard isOn, trigger.includes(event) else { return false }
        if trigger.isChat || trigger.hasOptionalMessage && needsMessage, event.spokenWords(leavingOut: command) == nil { return false }
        if trigger == .reward, !reward.isEmpty, event.details.reward?.localizedCaseInsensitiveCompare(reward) != .orderedSame { return false }
        guard trigger.unit != nil, comparison != .any else { return true }
        guard let given = event.details.amount else { return false }
        return comparison == .exactly ? given == amount : given >= amount
    }

    /// The more a rule asks for, the higher it ranks.
    fileprivate var rank: (Int, Int, Int, Decimal) {
        let comparison = trigger.unit == nil ? .any : comparison
        let strictness = switch comparison {
        case .any: 0
        case .atLeast: 1
        case .exactly: 2
        }
        return (trigger == .subscriberMessage ? 0 : 1, trigger == .reward && !reward.isEmpty ? 1 : 0, strictness, comparison == .any ? 0 : amount)
    }
}

extension [SpeechRule] {
    /// The rule to read an event by. When several match, an exact amount wins over the highest minimum.
    public func best(for event: StreamEvent, leavingOut command: VoiceCommand = VoiceCommand()) -> SpeechRule? {
        filter { $0.matches(event, leavingOut: command) }.max { $0.rank < $1.rank }
    }
}

private extension ChatDetails {
    var isFromSubscriber: Bool {
        role != .broadcaster && (badges ?? []).contains { $0.hasPrefix("subscriber/") || $0.hasPrefix("founder/") }
    }
}
