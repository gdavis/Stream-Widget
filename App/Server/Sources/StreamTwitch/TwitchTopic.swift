/// Something Twitch only tells a channel's own account, named by its subscription type.
public enum TwitchTopic: String, CaseIterable, Sendable {
    case follow = "channel.follow"
    case reward = "channel.channel_points_custom_reward_redemption.add"
    case automaticReward = "channel.channel_points_automatic_reward_redemption.add"
    case bits = "channel.bits.use"
    case hypeTrainStart = "channel.hype_train.begin"
    case hypeTrainEnd = "channel.hype_train.end"
    case charity = "channel.charity_campaign.donate"
    case goal = "channel.goal.end"
    case poll = "channel.poll.end"
    case prediction = "channel.prediction.end"

    var version: String {
        switch self {
        case .follow, .automaticReward, .hypeTrainStart, .hypeTrainEnd: "2"
        case .reward, .bits, .charity, .goal, .poll, .prediction: "1"
        }
    }

    /// The read-only permission this needs.
    var scope: String {
        switch self {
        case .follow: "moderator:read:followers"
        case .reward, .automaticReward: "channel:read:redemptions"
        case .bits: "bits:read"
        case .hypeTrainStart, .hypeTrainEnd: "channel:read:hype_train"
        case .charity: "channel:read:charity"
        case .goal: "channel:read:goals"
        case .poll: "channel:read:polls"
        case .prediction: "channel:read:predictions"
        }
    }

    func condition(for user: TwitchUser) -> [String: String] {
        var condition = ["broadcaster_user_id": user.id]
        if self == .follow { condition["moderator_user_id"] = user.id }
        return condition
    }
}
