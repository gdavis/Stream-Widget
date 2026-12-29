import Foundation
import StreamEvents

extension TwitchEvent.Post {
    private struct Payload<Event: Decodable>: Decodable {
        struct Body: Decodable { let event: Event }
        let payload: Body
    }

    private struct Viewer: Decodable {
        let userId: String
        let userName: String
    }

    /// Reads something Twitch only tells the streamer. Returns nothing for what isn't worth showing.
    init?(_ topic: TwitchTopic, messageID: String, data: Data) throws {
        func read<Event: Decodable>(_: Event.Type) throws -> Event {
            let message: Payload<Event> = try TwitchAPI.decode(data)
            return message.payload.event
        }
        func post(_ id: String, _ kind: StreamEvent.Kind, _ message: String, from viewer: Viewer? = nil, details: EventDetails = EventDetails()) -> Self {
            Self(id: id, userID: viewer?.userId, author: viewer?.userName, kind: kind, message: message, details: details)
        }

        switch topic {
        case .follow:
            let viewer = try read(Viewer.self)
            self = post("follow-\(viewer.userId)", .follow, "\(viewer.userName) is now following!", from: viewer)
        case .reward:
            let viewer = try read(Viewer.self), redemption = try read(Redemption.self)
            self = post(redemption.id, .reward, "\(viewer.userName) redeemed \(redemption.reward.title)", from: viewer, details: EventDetails(
                amount: Decimal(redemption.reward.cost), reward: redemption.reward.title, words: redemption.userInput
            ))
        case .automaticReward:
            // highlighted messages are already marked in chat
            let redemption = try read(AutomaticRedemption.self)
            guard redemption.reward.type != "send_highlighted_message" else { return nil }
            let viewer = try read(Viewer.self)
            self = post(redemption.id, .reward, "\(viewer.userName) \(redemption.summary)", from: viewer, details: EventDetails(
                amount: redemption.reward.channelPoints.map { Decimal($0) }
            ))
        case .bits:
            // cheers already arrive with their message in chat
            let use = try read(BitsUse.self)
            guard use.type != "cheer" else { return nil }
            let viewer = try read(Viewer.self)
            self = post(messageID, .powerUp, "\(viewer.userName) used \(use.name) for \(use.bits) bits", from: viewer, details: EventDetails(amount: Decimal(use.bits)))
        case .hypeTrainStart:
            self = post("start-\(try read(HypeTrain.self).id)", .hypeTrain, "A hype train has started!")
        case .hypeTrainEnd:
            let train = try read(HypeTrain.self)
            self = post("end-\(train.id)", .hypeTrain, "The hype train reached level \(train.level)!")
        case .charity:
            let viewer = try read(Viewer.self), donation = try read(Donation.self)
            self = post(donation.id, .charity, "\(viewer.userName) donated \(donation.amount.formatted) to \(donation.charityName)", from: viewer, details: EventDetails(amount: donation.amount.total))
        case .goal:
            let goal = try read(Goal.self)
            guard goal.isAchieved else { return nil }
            self = post(goal.id, .goal, "Goal reached: \(goal.summary)")
        case .poll:
            let poll = try read(Poll.self)
            guard let result = poll.result else { return nil }
            self = post(poll.id, .poll, "Poll “\(poll.title)”: \(result)")
        case .prediction:
            let prediction = try read(Prediction.self)
            guard let winner = prediction.outcomes.first(where: { $0.id == prediction.winningOutcomeId }) else { return nil }
            self = post(prediction.id, .prediction, "Prediction “\(prediction.title)”: \(winner.title) won")
        }
    }
}

private struct Redemption: Decodable {
    struct Reward: Decodable {
        let title: String
        let cost: Int
    }

    let id: String
    let reward: Reward
    /// Never shown in the widget, because the viewer wrote it for the streamer.
    let userInput: String?
}

private struct AutomaticRedemption: Decodable {
    struct Reward: Decodable {
        let type: String
        let channelPoints: Int?
    }

    let id: String
    let reward: Reward

    var summary: String {
        reward.type == "single_message_bypass_sub_mode" ? "sent a message in sub-only mode" : "unlocked an emote"
    }
}

private struct BitsUse: Decodable {
    struct PowerUp: Decodable { let type: String }
    struct CustomPowerUp: Decodable { let title: String }
    let type: String
    let bits: Int
    let powerUp: PowerUp?
    let customPowerUp: CustomPowerUp?

    var name: String {
        switch powerUp?.type {
        case "message_effect": "Message Effects"
        case "celebration": "On-Screen Celebration"
        case "gigantify_an_emote": "Gigantify an Emote"
        default: customPowerUp?.title ?? "a Power-up"
        }
    }
}

private struct HypeTrain: Decodable {
    let id: String
    let level: Int
}

private struct Donation: Decodable {
    struct Amount: Decodable {
        let value: Int
        let decimalPlaces: Int
        let currency: String

        var total: Decimal { Decimal(value) / pow(10, decimalPlaces) }
        var formatted: String { total.formatted(.currency(code: currency)) }
    }

    let id: String
    let charityName: String
    let amount: Amount
}

private struct Goal: Decodable {
    let id: String
    let type: String
    let description: String
    let isAchieved: Bool
    let targetAmount: Int

    var summary: String {
        let unit = switch type {
        case "follow": "followers"
        case "new_bit": "bits"
        case "new_cheerer": "cheerers"
        default: "subs"
        }
        let target = "\(targetAmount.formatted()) \(unit)"
        return description.isEmpty ? target : "\(description) (\(target))"
    }
}

private struct Poll: Decodable {
    struct Choice: Decodable {
        let title: String
        let votes: Int
    }

    let id: String
    let title: String
    let choices: [Choice]

    /// Nothing when nobody voted.
    var result: String? {
        guard let most = choices.map(\.votes).max(), most > 0 else { return nil }
        let winners = choices.filter { $0.votes == most }.map(\.title)
        let votes = "\(most) \(most == 1 ? "vote" : "votes")"
        return winners.count == 1 ? "\(winners[0]) won with \(votes)" : "\(winners.formatted(.list(type: .and))) tied with \(votes) each"
    }
}

private struct Prediction: Decodable {
    struct Outcome: Decodable {
        let id: String
        let title: String
    }

    let id: String
    let title: String
    let winningOutcomeId: String
    let outcomes: [Outcome]
}
