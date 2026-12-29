import Foundation
import StreamEvents

/// What Hail says and shows for an event.
public struct SpokenMessage: Equatable, Sendable {
    // the most that Hail accepts
    private static let senderLimit = 60
    private static let reasonLimit = 80
    private static let textLimit = 500
    /// About 20 seconds of speech.
    private static let wordsLimit = 300

    public let sender: String
    /// Shown beside the sender, such as "cheered 500 bits".
    public let reason: String?
    /// Exactly what's said.
    public let text: String

    public init(_ event: StreamEvent, for trigger: SpeechRule.Trigger, leavingOut command: VoiceCommand = VoiceCommand()) {
        let reason = trigger.reason(for: event)
        self.reason = reason?.clipped(to: Self.reasonLimit)
        guard let viewer = event.author else {
            sender = trigger.title
            text = event.message.clipped(to: Self.textLimit)
            return
        }
        sender = viewer.clipped(to: Self.senderLimit)
        let name = viewer.replacing("_", with: " ")
        let words = event.spokenWords(leavingOut: command)?.clipped(to: Self.wordsLimit)
        let sentence = switch (words, reason) {
        case (let words?, _) where trigger.isChat: "\(name) says: \(words)"
        case (let words?, let reason?) where trigger == .reward: "\(name) \(reason): \(words)"
        case (let words?, let reason?): "\(name) \(reason) and says: \(words)"
        case (let words?, nil): "\(name) says: \(words)"
        case (nil, let reason?): "\(name) \(reason)."
        case (nil, nil): event.message
        }
        text = sentence.clipped(to: Self.textLimit)
    }
}

extension StreamEvent {
    /// What the viewer wrote, without emotes.
    var writtenWords: String? { kind == .chat ? chat?.words(in: message) ?? message : details.words }

    /// What the viewer wrote, made suitable for reading aloud. Nothing when there are no words in it.
    func spokenWords(leavingOut command: VoiceCommand) -> String? {
        guard let text = writtenWords.map({ command.applied(to: $0).text.readable }), text.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }
        return text
    }
}

extension SpeechRule.Trigger {
    public var title: String {
        switch self {
        case .highlightedMessage: "Highlighted message"
        case .subscriberMessage: "Subscriber’s chat message"
        case .cheer: "Cheer"
        case .powerUp: "Power-up"
        case .charity: "Charity donation"
        case .resub: "Resub"
        case .newSub: "New sub"
        case .giftedSubs: "Gifted subs"
        case .raid: "Raid"
        case .reward: "Channel point reward"
        case .follow: "Follow"
        case .hypeTrain: "Hype train"
        case .goal: "Goal reached"
        case .poll: "Poll result"
        case .prediction: "Prediction result"
        }
    }

    fileprivate func reason(for event: StreamEvent) -> String? {
        let amount = event.details.amount ?? 1
        func count(_ one: String, _ many: String) -> String { "\(amount.formatted()) \(amount == 1 ? one : many)" }
        return switch self {
        case .highlightedMessage: "highlighted a message"
        case .cheer: "cheered \(count("bit", "bits"))"
        case .resub: "subscribed for \(count("month", "months"))"
        case .newSub: "subscribed"
        case .giftedSubs: "gifted \(count("sub", "subs"))"
        case .raid: "raided with \(count("viewer", "viewers"))"
        case .follow: "followed"
        case .powerUp, .charity, .reward: event.author.map { String(event.message.trimmingPrefix("\($0) ")) }
        case .subscriberMessage, .hypeTrain, .goal, .poll, .prediction: nil
        }
    }
}

private extension String {
    /// Says "a link" for each address and shortens drawn-out letters and punctuation.
    var readable: String {
        var text = self
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        for link in (detector?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? []).reversed() {
            if let range = Range(link.range, in: text) { text.replaceSubrange(range, with: "a link") }
        }
        return text.replacing(/([^\d\s])\1{3,}/) { String(repeating: String($0.output.1), count: 3) }
    }

    /// Cuts text off after a whole word if it can. Hail counts Unicode scalars.
    func clipped(to limit: Int) -> String {
        guard unicodeScalars.count > limit else { return self }
        var start = ""
        var count = 1
        for character in self {
            count += character.unicodeScalars.count
            guard count <= limit else { break }
            start.append(character)
        }
        let end = start.lastIndex(where: \.isWhitespace) ?? start.endIndex
        return start[..<end] + "…"
    }
}
