import Foundation
import StreamEvents
@testable import StreamTwitch
import Testing

struct TwitchNoticeTests {
    private static let viewer = #""user_id":"7","user_login":"ronni","user_name":"Ronni""#

    private func post(_ topic: TwitchTopic, _ event: String) throws -> TwitchEvent.Post? {
        let message = #"{"metadata":{"message_id":"m1"},"payload":{"subscription":{},"event":{\#(event)}}}"#
        return try TwitchEvent.Post(topic, messageID: "m1", data: Data(message.utf8))
    }

    @Test(arguments: [
        (TwitchTopic.follow, #""followed_at":"2026-01-01T00:00:00.17106713Z""#, StreamEvent.Kind.follow, "Ronni is now following!"),
        (.reward, #""id":"1","user_input":"secret text","status":"unfulfilled","reward":{"id":"r","title":"Pick a song","cost":100,"prompt":""}"#, .reward, "Ronni redeemed Pick a song"),
        (.automaticReward, #""id":"1","reward":{"type":"single_message_bypass_sub_mode","channel_points":100,"emote":null},"message":{"text":"hi","fragments":[]}"#, .reward, "Ronni sent a message in sub-only mode"),
        (.bits, #""bits":50,"type":"power_up","power_up":{"type":"celebration","emote":null,"message_effect_id":null},"custom_power_up":null"#, .powerUp, "Ronni used On-Screen Celebration for 50 bits"),
        (.bits, #""bits":75,"type":"custom_power_up","power_up":null,"custom_power_up":{"title":"Confetti","reward_id":"r"}"#, .powerUp, "Ronni used Confetti for 75 bits")
    ])
    func viewerActivityNamesTheViewer(topic: TwitchTopic, event: String, kind: StreamEvent.Kind, message: String) throws {
        let post = try #require(try post(topic, Self.viewer + "," + event))
        #expect(post.kind == kind)
        #expect(post.message == message)
        #expect(post.author == "Ronni")
        #expect(post.userID == "7")
    }

    @Test func rewardsKeepTheirCostAndWhatTheViewerWrote() throws {
        let post = try #require(try post(.reward, Self.viewer + #","id":"1","user_input":"jazz","reward":{"id":"r","title":"Pick a song","cost":100}"#))
        #expect(post.details == EventDetails(amount: 100, reward: "Pick a song", words: "jazz"))
    }

    @Test func donationsShowTheirAmount() throws {
        let post = try #require(try post(.charity, Self.viewer + #","id":"1","charity_name":"Example Fund","amount":{"value":1550,"decimal_places":2,"currency":"USD"}"#))
        #expect(post.message == "Ronni donated \(Decimal(15.5).formatted(.currency(code: "USD"))) to Example Fund")
        #expect(post.details.amount == 15.5)
    }

    @Test(arguments: [
        (TwitchTopic.hypeTrainStart, #""id":"1","level":1,"total":100"#, "A hype train has started!"),
        (.hypeTrainEnd, #""id":"1","level":3,"total":900"#, "The hype train reached level 3!"),
        (.goal, #""id":"1","type":"follow","description":"","is_achieved":true,"current_amount":100,"target_amount":100"#, "Goal reached: 100 followers"),
        (.goal, #""id":"1","type":"subscription","description":"New mic","is_achieved":true,"current_amount":9,"target_amount":5"#, "Goal reached: New mic (5 subs)"),
        (.poll, #""id":"1","title":"Tabs?","status":"completed","choices":[{"id":"a","title":"Yes","votes":1},{"id":"b","title":"No","votes":0}]"#, "Poll “Tabs?”: Yes won with 1 vote"),
        (.prediction, #""id":"1","title":"Pass?","status":"resolved","winning_outcome_id":"b","outcomes":[{"id":"a","title":"Yes"},{"id":"b","title":"No"}]"#, "Prediction “Pass?”: No won")
    ])
    func channelActivityHasNoViewer(topic: TwitchTopic, event: String, message: String) throws {
        let post = try #require(try post(topic, event))
        #expect(post.message == message)
        #expect(post.author == nil)
    }

    @Test(arguments: [
        (TwitchTopic.bits, viewer + #","bits":100,"type":"cheer","power_up":null,"custom_power_up":null"#),
        (.automaticReward, viewer + #","id":"1","reward":{"type":"send_highlighted_message","channel_points":100,"emote":null},"message":null"#),
        (.goal, #""id":"1","type":"follow","description":"","is_achieved":false,"current_amount":1,"target_amount":100"#),
        (.poll, #""id":"1","title":"Tabs?","status":"completed","choices":[{"id":"a","title":"Yes","votes":0}]"#),
        (.prediction, #""id":"1","title":"Pass?","status":"canceled","winning_outcome_id":"","outcomes":[{"id":"a","title":"Yes"}]"#)
    ])
    func whatIsNotWorthShowingIsLeftOut(topic: TwitchTopic, event: String) throws {
        #expect(try post(topic, event) == nil)
    }

    @Test func onlyReadPermissionsAreRequested() {
        for topic in TwitchTopic.allCases {
            #expect(topic.scope.split(separator: ":").contains("read"))
        }
    }
}

@MainActor
struct FollowTests {
    private let events = EventManager()

    private func follow(_ names: String..., with publisher: TwitchPublisher) {
        for name in names {
            publisher.handle(.posted(.init(id: "follow-\(name)", userID: name, author: name, kind: .follow, message: "\(name) is now following!")))
        }
    }

    private var shown: [String] { events.feed.map(\.message) }

    @Test func followsThatArriveTogetherShareAnEntry() {
        let publisher = TwitchPublisher(events: events)
        events.startSession()
        follow("a", with: publisher)
        #expect(shown == ["a is now following!"])
        follow("b", with: publisher)
        #expect(shown == ["a and 1 other are now following!"])
        follow("c", "a", "b", with: publisher)
        #expect(shown == ["a and 2 others are now following!"])
    }

    @Test func laterFollowsGetTheirOwnEntry() {
        let publisher = TwitchPublisher(events: events, followWindow: 0)
        events.startSession()
        follow("a", "b", "a", with: publisher)
        #expect(shown == ["a is now following!", "b is now following!"])
    }

    @Test func aRemovedEntryIsNotJoined() {
        let publisher = TwitchPublisher(events: events)
        events.startSession()
        follow("a", with: publisher)
        publisher.handle(.removed(.user("a")))
        follow("b", with: publisher)
        #expect(shown == ["b is now following!"])
    }
}
