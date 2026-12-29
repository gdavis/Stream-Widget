import Foundation
import StreamEvents
@testable import StreamTwitch
import Testing

struct TwitchMessageTests {
    private func event(_ line: String) -> TwitchEvent? {
        IRCMessage(line).flatMap(TwitchEvent.init)
    }

    private func post(_ line: String) throws -> TwitchEvent.Post {
        guard case .posted(let post) = try #require(event(line)) else { throw CancellationError() }
        return post
    }

    @Test func chatKeepsItsColorRoleAndEmotes() throws {
        let post = try post("@badges=moderator/1,subscriber/12;color=#0D4200;display-name=Dallas;emotes=25:0-4,12-16/1902:6-10;id=m1;room-id=1337;user-id=42 :ronni!ronni@ronni.tmi.twitch.tv PRIVMSG #dallas :Kappa Keepo Kappa")
        #expect(post.kind == .chat)
        #expect(post.author == "Dallas")
        #expect(post.userID == "42")
        #expect(post.message == "Kappa Keepo Kappa")
        #expect(post.chat?.color == "#0D4200")
        #expect(post.chat?.role == .moderator)
        #expect(post.chat?.badges == ["moderator/1", "subscriber/12"])
        #expect(post.chat?.fragments(of: post.message) == [
            .emote(id: "25", name: "Kappa"), .text(" "), .emote(id: "1902", name: "Keepo"), .text(" "), .emote(id: "25", name: "Kappa")
        ])
    }

    @Test func emojiBeforeAnEmoteDoNotMoveIt() throws {
        let post = try post("@emotes=25:3-7;id=m1 :a!a@a PRIVMSG #c :👍🏽 Kappa")
        #expect(post.chat?.fragments(of: post.message) == [.text("👍🏽 "), .emote(id: "25", name: "Kappa")])
    }

    @Test(arguments: ["25:0-99", "25:4-1", "25:-", "junk", "25:0-1,0-1"])
    func badEmotePositionsLoseNoText(emotes: String) throws {
        let post = try post("@emotes=\(emotes);id=m1 :a!a@a PRIVMSG #c :hello")
        let text = try #require(post.chat).fragments(of: post.message).map { fragment in
            switch fragment {
            case .text(let text): text
            case .emote(_, let name): name
            }
        }
        #expect(text.joined() == "hello")
    }

    @Test(arguments: [":) hi: there", "\u{301}odd start", "a  b", ":"])
    func textIsReadExactly(text: String) throws {
        #expect(try post("@id=m1 :a!a@a PRIVMSG #c :\(text)").message == text)
    }

    @Test func actionsAreReadWithoutTheirMarker() throws {
        #expect(try post("@id=m1 :a!a@a PRIVMSG #c :\u{1}ACTION waves\u{1}").message == "waves")
    }

    @Test(arguments: [
        ("100", "cheer100", "Ronni cheered 100 bits"),
        ("1", "Cheer1", "Ronni cheered 1 bit"),
        ("150", "cheer100 nice work Kappa50", "Ronni cheered 150 bits “nice work”"),
        ("100", "cheer100 made an mp3", "Ronni cheered 100 bits “cheer100 made an mp3”")
    ])
    func cheersShowTheirBits(bits: String, text: String, expected: String) throws {
        let post = try post("@bits=\(bits);display-name=Ronni;id=m1 :ronni!ronni@ronni PRIVMSG #c :\(text)")
        #expect(post.kind == .cheer)
        #expect(post.message == expected)
    }

    @Test(arguments: [("msg-id=highlighted-message;", true), ("", false)])
    func highlightedMessagesAreMarked(tag: String, isHighlighted: Bool) throws {
        let post = try post("@display-name=ronni;id=m1;\(tag)user-id=1 :ronni!r@r PRIVMSG #dallas :look here")
        #expect(post.kind == .chat)
        #expect(post.message == "look here")
        #expect(post.chat?.isHighlighted == isHighlighted)
    }

    @Test func aCheersWordsLeaveOutItsBitsAndEmotes() throws {
        let post = try post("@bits=100;display-name=Ronni;emotes=25:9-13;id=m1 :ronni!ronni@ronni PRIVMSG #c :cheer100 Kappa nice work")
        #expect(post.details.amount == 100)
        #expect(post.details.words == "nice work")
    }

    @Test func aCheerKeepsItsVoiceCommand() throws {
        let post = try post("@bits=1000;display-name=Ronni;id=m1 :ronni!ronni@ronni PRIVMSG #c :cheer1000 voiceRussell Hey this message is in Russell's voice!")
        #expect(post.details.words == "voiceRussell Hey this message is in Russell's voice!")
    }

    @Test(arguments: [
        ("resub;msg-param-cumulative-months=6", 6), ("sub;msg-param-cumulative-months=1", nil), ("subgift", 1),
        ("submysterygift;msg-param-mass-gift-count=20", 20), ("raid;msg-param-viewerCount=42", 42)
    ] as [(String, Decimal?)])
    func noticesKeepTheirAmount(tags: String, amount: Decimal?) throws {
        let post = try post(#"@display-name=ronni;id=m1;msg-id=\#(tags);system-msg=Something\shappened :tmi.twitch.tv USERNOTICE #dallas"#)
        #expect(post.details.amount == amount)
    }

    @Test func resubsIncludeTheViewersNote() throws {
        let post = try post(#"@display-name=ronni;id=m1;login=ronni;msg-id=resub;system-msg=ronni\shas\ssubscribed\sfor\s6\smonths!;user-id=1 :tmi.twitch.tv USERNOTICE #dallas :Great stream -- keep it up!"#)
        #expect(post.kind == .subscription)
        #expect(post.message == "ronni has subscribed for 6 months! “Great stream -- keep it up!”")
        #expect(post.details.words == "Great stream -- keep it up!")
    }

    @Test(arguments: [
        ("sub", StreamEvent.Kind.subscription), ("subgift", .giftedSubscription), ("submysterygift", .giftedSubscription), ("raid", .raid)
    ])
    func noticesWithoutANoteAreRead(notice: String, kind: StreamEvent.Kind) throws {
        let post = try post(#"@display-name=ronni;id=m1;msg-id=\#(notice);system-msg=Something\shappened :tmi.twitch.tv USERNOTICE #dallas"#)
        #expect(post.kind == kind)
        #expect(post.message == "Something happened")
    }

    @Test(arguments: [("42", "devclub has raided with 42 viewers!"), ("1", "devclub has raided with 1 viewer!")])
    func raidsStartWithTheRaider(viewers: String, expected: String) throws {
        let post = try post(#"@display-name=devclub;id=m1;msg-id=raid;msg-param-displayName=devclub;msg-param-viewerCount=\#(viewers);system-msg=\#(viewers)\sraiders\sfrom\sdevclub\shave\sjoined! :tmi.twitch.tv USERNOTICE #dallas"#)
        #expect(post.message == expected)
    }

    @Test func otherNoticesAndChannelsAreLeftOut() {
        #expect(event("@display-name=a;id=m1;msg-id=viewermilestone;system-msg=Hi :tmi.twitch.tv USERNOTICE #c") == nil)
        #expect(event("@id=m1;room-id=1;source-room-id=2 :a!a@a PRIVMSG #c :from another channel") == nil)
        #expect(event("@id=m1;room-id=1;source-room-id=1 :a!a@a PRIVMSG #c :from this one") != nil)
        #expect(event(":tmi.twitch.tv 001 justinfan1 :Welcome, GLHF!") == nil)
    }

    @Test func removalsAreRead() {
        #expect(event("@login=a;target-msg-id=m1 :tmi.twitch.tv CLEARMSG #c :text") == .removed(.message("m1")))
        #expect(event("@ban-duration=60;room-id=1;target-user-id=42 :tmi.twitch.tv CLEARCHAT #c :a") == .removed(.user("42")))
        #expect(event("@room-id=1 :tmi.twitch.tv CLEARCHAT #c") == .removed(.everything))
    }

    @Test(arguments: ["pixelpilot", " PixelPilot ", "@pixelpilot", "#pixelpilot", "https://www.twitch.tv/pixelpilot", "twitch.tv/pixelpilot/videos?a=b"])
    func channelsAcceptNamesAndAddresses(text: String) {
        #expect(TwitchChannel(text)?.name == "pixelpilot")
    }

    @Test(arguments: ["", "two words", "a,b", "a\r\nQUIT", "https://example.com/a", "abcdefghijklmnopqrstuvwxyz"])
    func otherTextIsNotAChannel(text: String) {
        #expect(TwitchChannel(text) == nil)
    }
}

@MainActor
struct TwitchPublisherTests {
    private let events = EventManager()
    private let publisher: TwitchPublisher

    init() {
        publisher = TwitchPublisher(events: events)
    }

    private func post(_ id: String, user: String = "1", kind: StreamEvent.Kind = .chat, batch: String? = nil) {
        publisher.handle(.posted(.init(id: id, userID: user, author: "viewer\(user)", kind: kind, message: id, giftBatch: batch)))
    }

    private var shown: [String] { events.feed.map(\.message) }

    @Test func messagesShowOnlyDuringARealSession() {
        post("early")
        events.startSession(isSimulated: true)
        post("test")
        #expect(events.events.isEmpty)
        events.startSession()
        post("live")
        #expect(shown == ["live"])
        #expect(events.feed.first?.category == .community)
        events.endSession()
        post("late")
        #expect(shown == ["live"])
    }

    @Test func repeatedMessagesShowOnce() {
        events.startSession()
        post("a")
        post("a")
        #expect(shown == ["a"])
    }

    @Test func aBatchOfGiftsShowsOnce() {
        events.startSession()
        post("five gifts", kind: .giftedSubscription, batch: "x")
        for index in 1...5 { post("gift \(index)", kind: .giftedSubscription, batch: "x") }
        post("single gift", kind: .giftedSubscription)
        post("another single gift", kind: .giftedSubscription)
        #expect(shown == ["five gifts", "single gift", "another single gift"])
    }

    @Test func removalsOnTwitchHideMessagesEvenAfterTheSession() {
        events.startSession()
        post("a", user: "1")
        post("b", user: "2")
        post("c", user: "2")
        post("d", user: "3")
        publisher.handle(.removed(.message("a")))
        #expect(shown == ["b", "c", "d"])
        events.endSession()
        publisher.handle(.removed(.user("2")))
        #expect(shown == ["d"])
        #expect(events.events.count == 4)
        publisher.handle(.removed(.message("unknown")))
        #expect(shown == ["d"])
    }

    @Test func clearingChatOnTwitchKeepsProjectWork() throws {
        events.startSession()
        try events.add("Fixing a bug", source: .manual)
        post("a")
        publisher.handle(.removed(.everything))
        #expect(shown == ["Fixing a bug"])
    }
}
