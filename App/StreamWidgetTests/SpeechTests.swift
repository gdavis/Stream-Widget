import CoreGraphics
import Foundation
import ImageIO
import MCP
import StreamEvents
@testable import StreamSpeech
import Testing
import UniformTypeIdentifiers

private func event(
    _ kind: StreamEvent.Kind, from author: String? = "mossy_dev", _ message: String = "", amount: Decimal? = nil, reward: String? = nil,
    words: String? = nil, chat: ChatDetails? = nil
) -> StreamEvent {
    StreamEvent(
        sessionID: UUID(), source: .twitch, author: author, kind: kind, chat: chat,
        details: EventDetails(amount: amount, reward: reward, words: words), message: message
    )
}

struct SpeechRuleTests {
    private let subscriber = ChatDetails(role: .subscriber, badges: ["subscriber/12"])

    @Test func theStandardRulesReadHighlightsBigCheersAndResubMessages() {
        let rules = SpeechRule.standard
        #expect(rules.best(for: event(.chat, "look", chat: ChatDetails(isHighlighted: true)))?.trigger == .highlightedMessage)
        #expect(rules.best(for: event(.chat, "hello", chat: subscriber)) == nil)
        #expect(rules.best(for: event(.cheer, amount: 99)) == nil)
        #expect(rules.best(for: event(.cheer, amount: 100))?.trigger == .cheer)
        #expect(rules.best(for: event(.subscription, amount: 6, words: "hi"))?.trigger == .resub)
        #expect(rules.best(for: event(.subscription, amount: 6)) == nil)
        #expect(rules.best(for: event(.subscription, words: "")) == nil)
    }

    @Test func anExactAmountWinsOverTheHighestMinimum() {
        let rules = [
            SpeechRule(trigger: .cheer, voice: "any"),
            SpeechRule(trigger: .cheer, comparison: .atLeast, amount: 500, voice: "500 up"),
            SpeechRule(trigger: .cheer, comparison: .exactly, amount: 1000, voice: "1000"),
            SpeechRule(trigger: .cheer, comparison: .atLeast, amount: 100, voice: "100 up")
        ]
        let voices = [1, 100, 499, 500, 1000, 1001].map { rules.best(for: event(.cheer, amount: Decimal($0)))?.voice }
        #expect(voices == ["any", "100 up", "100 up", "500 up", "1000", "500 up"])
    }

    @Test func aRuleThatIsOffReadsNothing() {
        var rule = SpeechRule(trigger: .follow)
        #expect([rule].best(for: event(.follow)) != nil)
        rule.isOn = false
        #expect([rule].best(for: event(.follow)) == nil)
    }

    @Test func aNamedRewardWinsAndLeavesOutOthers() {
        let song = SpeechRule(trigger: .reward, reward: "pick a song", voice: "song")
        let all = SpeechRule(trigger: .reward, comparison: .atLeast, amount: 100, voice: "all")
        #expect([song, all].best(for: event(.reward, amount: 500, reward: "Pick a Song"))?.voice == "song")
        #expect([song, all].best(for: event(.reward, amount: 500, reward: "Hydrate"))?.voice == "all")
        #expect([song].best(for: event(.reward, amount: 500, reward: "Hydrate")) == nil)
    }

    @Test func subscribersAreToldByTheirBadgeAndHighlightsComeFirst() {
        let rules = [SpeechRule(trigger: .subscriberMessage), SpeechRule(trigger: .highlightedMessage)]
        let moderator = ChatDetails(role: .moderator, badges: ["moderator/1", "subscriber/3"])
        let streamer = ChatDetails(role: .broadcaster, badges: ["broadcaster/1", "subscriber/3"])
        let highlight = ChatDetails(role: .subscriber, badges: ["subscriber/3"], isHighlighted: true)
        #expect(rules.best(for: event(.chat, "hi", chat: moderator))?.trigger == .subscriberMessage)
        #expect(rules.best(for: event(.chat, "hi", chat: streamer)) == nil)
        #expect(rules.best(for: event(.chat, "hi", chat: ChatDetails(badges: ["vip/1"]))) == nil)
        #expect(rules.best(for: event(.chat, "hi", chat: highlight))?.trigger == .highlightedMessage)
    }

    @Test func aMessageOfOnlyEmotesIsNotRead() {
        let emotes = ChatDetails(emotes: [.init(id: "1", start: 0, end: 2)], isHighlighted: true)
        #expect(SpeechRule.standard.best(for: event(.chat, "LUL !!", chat: emotes)) == nil)
    }

    @Test func rulesSurviveBeingSaved() throws {
        let rules = SpeechRule.standard + [SpeechRule(trigger: .charity, comparison: .exactly, amount: 4.2, voice: "a")]
        #expect(try JSONDecoder().decode([SpeechRule].self, from: JSONEncoder().encode(rules)) == rules)
    }
}

struct SpokenMessageTests {
    @Test(arguments: [
        (SpeechRule.Trigger.cheer, event(.cheer, amount: 500, words: "keep it up!"), "cheered 500 bits", "mossy dev cheered 500 bits and says: keep it up!"),
        (.cheer, event(.cheer, amount: 1), "cheered 1 bit", "mossy dev cheered 1 bit."),
        (.resub, event(.subscription, amount: 6, words: "hi"), "subscribed for 6 months", "mossy dev subscribed for 6 months and says: hi"),
        (.highlightedMessage, event(.chat, "hi"), "highlighted a message", "mossy dev says: hi"),
        (.subscriberMessage, event(.chat, "hi"), nil, "mossy dev says: hi"),
        (.giftedSubs, event(.giftedSubscription, amount: 1), "gifted 1 sub", "mossy dev gifted 1 sub."),
        (.raid, event(.raid, amount: 42), "raided with 42 viewers", "mossy dev raided with 42 viewers."),
        (.reward, event(.reward, "mossy_dev redeemed Pick a song", words: "jazz"), "redeemed Pick a song", "mossy dev redeemed Pick a song: jazz")
    ] as [(SpeechRule.Trigger, StreamEvent, String?, String)])
    func viewersAreNamedWithWhatTheyDid(trigger: SpeechRule.Trigger, event: StreamEvent, reason: String?, text: String) {
        let message = SpokenMessage(event, for: trigger)
        #expect(message.sender == "mossy_dev")
        #expect(message.reason == reason)
        #expect(message.text == text)
    }

    @Test func activityWithoutAViewerIsNamedAfterItsType() {
        let message = SpokenMessage(event(.hypeTrain, from: nil, "A hype train has started!"), for: .hypeTrain)
        #expect(message.sender == "Hype train")
        #expect(message.reason == nil)
        #expect(message.text == "A hype train has started!")
    }

    @Test(arguments: [
        ("see https://example.com/a?b=c now", "see a link now"),
        ("example.com and twitch.tv/me", "a link and a link"),
        ("nooooooo way!!!!!!", "nooo way!!!"),
        ("I got 1000000 points", "I got 1000000 points"),
        ("  two\n lines ", "two lines"),
        ("well... ok", "well... ok")
    ])
    func messagesAreMadeEasyToHear(written: String, spoken: String) {
        #expect(event(.chat, written).spokenWords(leavingOut: VoiceCommand()) == spoken)
    }

    @Test(arguments: ["", "  ", "!!!", "👍👍"])
    func messagesWithoutWordsAreNotRead(written: String) {
        #expect(event(.chat, written).spokenWords(leavingOut: VoiceCommand()) == nil)
    }

    @Test func everythingFitsWhatHailAccepts() {
        let long = String(repeating: "wonderful ", count: 200)
        for author in ["mossy_dev", nil] {
            let message = SpokenMessage(event(.reward, from: author, "mossy_dev redeemed \(long)", words: long), for: .reward)
            #expect(message.sender.unicodeScalars.count <= 60)
            #expect((message.reason ?? "").unicodeScalars.count <= 80)
            #expect(message.text.unicodeScalars.count <= 500)
        }
        let message = SpokenMessage(event(.chat, long), for: .highlightedMessage)
        #expect(message.text.hasSuffix("wonderful…"))
        let accents = SpokenMessage(event(.chat, "a" + String(repeating: "\u{301}", count: 900)), for: .highlightedMessage)
        #expect(accents.text.unicodeScalars.count <= 500)
    }
}

struct VoiceCommandTests {
    private static let names = [
        "Russell": "American", "Zoey": "American", "Elodie-Rose": "British", "Captain Silas Blackwater": "Characters", "The Snow Queen": "Characters",
        "Grub the Ogre": "Characters", "The Thing Under the Stairs": "Characters", "Morwenna of the Deep": "Characters"
    ]
    private static let voices = names.map { HailVoice(id: $0.key, name: $0.key, group: $0.value) }
    private let command = VoiceCommand(voices: voices)

    @Test(arguments: [
        ("voiceRussell Hey there!", "Hey there!", "Russell"),
        ("Hey VOICERUSSELL, there", "Hey there", "Russell"),
        ("hello there voicezoey", "hello there", "Zoey"),
        ("voiceZoey then voiceRussell", "then", "Zoey"),
        ("voiceElodie-Rose hi", "hi", "Elodie-Rose"),
        ("voiceBob hi", "voiceBob hi", nil),
        ("voice Russell hi", "voice Russell hi", nil),
        ("Russell voice hi", "Russell voice hi", nil),
        ("?!", "?!", nil)
    ] as [(String, String, String?)])
    func theFirstCommandDecidesAndNoneAreRead(written: String, text: String, voice: String?) {
        let result = command.applied(to: written)
        #expect(result.text == text)
        #expect(result.voice == voice)
    }

    @Test(arguments: [
        ("CaptainSilasBlackwater", "Captain Silas Blackwater"), ("Captain", "Captain Silas Blackwater"), ("silas", "Captain Silas Blackwater"),
        ("SnowQueen", "The Snow Queen"), ("Grub", "Grub the Ogre"), ("Stairs", "The Thing Under the Stairs"),
        ("The", nil), ("of", nil), ("CaptainBlackwater", nil)
    ] as [(String, String?)])
    func aPartOfANameWorksWhenOnlyOneVoiceHasIt(name: String, voice: String?) {
        #expect(command.applied(to: "voice\(name) hi").voice == voice)
    }

    @Test func aWholeNameWinsOverAPartOfAnother() {
        let voices = [HailVoice(id: "queen", name: "Queen", group: "a"), HailVoice(id: "snow", name: "The Snow Queen", group: "a")]
        let command = VoiceCommand(voices: voices)
        #expect(command.applied(to: "voiceQueen hi").voice == "queen")
        #expect(voices.map(command.example) == ["voiceQueen", "voiceSnow"])
    }

    @Test func nicknamesComeFirst() {
        let command = VoiceCommand(nicknames: [
            VoiceNickname(name: "Cap", voice: "Captain Silas Blackwater"), VoiceNickname(name: "Zoey", voice: "Russell")
        ], voices: Self.voices)
        #expect(command.applied(to: "voicecap ahoy").voice == "Captain Silas Blackwater")
        #expect(command.applied(to: "voiceCaptain ahoy").voice == "Captain Silas Blackwater")
        #expect(command.applied(to: "voiceZoey hi").voice == "Russell")
        #expect(command.example(for: HailVoice(id: "Captain Silas Blackwater", name: "Captain Silas Blackwater", group: "")) == "voiceCap")
    }

    @Test func everyExampleWorks() {
        for voice in Self.voices {
            #expect(command.applied(to: command.example(for: voice)).voice == voice.id)
        }
    }

    @Test(arguments: [("!{{VoiceName}}", "!russell hi"), ("{{VoiceName}}:", "Russell: hi"), ("[{{VoiceName}}]", "[Russell] hi")])
    func thePatternCanChange(pattern: String, written: String) {
        let result = VoiceCommand(pattern: pattern, voices: Self.voices).applied(to: written)
        #expect(result.text == "hi")
        #expect(result.voice == "Russell")
    }

    @Test func patternsAndNicknamesThatCannotWorkAreExplained() {
        #expect(VoiceCommand.problem(with: VoiceCommand.standardPattern) == nil)
        #expect(VoiceCommand.problem(with: "voice {{VoiceName}}") == .hasSpaces)
        #expect(VoiceCommand.problem(with: "voice") == .needsPlaceholder)
        #expect(VoiceCommand.problem(with: "{{VoiceName}}") == .needsPlaceholder)
        #expect(VoiceCommand.problem(with: "{{VoiceName}}2") == .endsInNumber)
        let nicknames = [VoiceNickname(name: "Cap", voice: "a")]
        #expect(nicknames.problem(with: "cap", for: UUID()) == .isTaken)
        #expect(nicknames.problem(with: "cap", for: nicknames[0].id) == nil)
        #expect(nicknames.problem(with: "my cap", for: UUID()) == .hasSpaces)
        #expect(nicknames.problem(with: "cap2", for: UUID()) == .endsInNumber)
    }

    @Test func aCheerIsReadInTheVoiceItAsksFor() throws {
        let cheer = event(.cheer, amount: 1000, words: "voiceRussell Hey!")
        let rule = try #require(SpeechRule.standard.best(for: cheer, leavingOut: command))
        #expect(rule.voice(for: cheer, using: command) == "Russell")
        #expect(SpokenMessage(cheer, for: .cheer, leavingOut: command).text == "mossy dev cheered 1,000 bits and says: Hey!")
    }

    @Test func aRuleCanKeepItsOwnVoice() {
        let highlight = event(.chat, "voiceRussell hi", chat: ChatDetails(isHighlighted: true))
        #expect(SpeechRule(trigger: .highlightedMessage, voice: "Zoey").voice(for: highlight, using: command) == "Zoey")
        #expect(SpeechRule(trigger: .highlightedMessage, voice: "Zoey", viewersChooseVoice: true).voice(for: highlight, using: command) == "Russell")
        #expect(SpokenMessage(highlight, for: .highlightedMessage, leavingOut: command).text == "mossy dev says: hi")
    }

    @Test func onlyACommandIsNoMessage() {
        let rules = SpeechRule.standard
        #expect(rules.best(for: event(.subscription, amount: 6, words: "voiceRussell"), leavingOut: command) == nil)
        #expect(rules.best(for: event(.chat, "voiceRussell", chat: ChatDetails(isHighlighted: true)), leavingOut: command) == nil)
        #expect(SpokenMessage(event(.cheer, amount: 100, words: "voiceRussell"), for: .cheer, leavingOut: command).text == "mossy dev cheered 100 bits.")
    }

    @Test func rulesSavedBeforeVoiceCommandsAreKept() throws {
        let saved = #"[{"id":"D464464D-D337-411C-A1D1-08A8D8BF1882","isOn":true,"trigger":"cheer","comparison":"atLeast","amount":250,"reward":"","needsMessage":false},{"id":"54865D6E-2922-43A1-97ED-0A34FF966698","isOn":false,"trigger":"highlightedMessage","comparison":"any","amount":1,"reward":"","needsMessage":false,"voice":"zoey"}]"#
        let rules = try JSONDecoder().decode([SpeechRule].self, from: Data(saved.utf8))
        #expect(rules.map(\.amount) == [250, 1])
        #expect(rules.map(\.voice) == [nil, "zoey"])
        #expect(rules.map(\.viewersChooseVoice) == [true, false])
    }
}

struct ViewerPictureTests {
    /// Random pixels, which compress badly.
    private func noise(width: Int, height: Int, alpha: UInt8 = 255) throws -> Data {
        var pixels = (0..<width * height).flatMap { _ in
            [UInt8.random(in: 0...alpha), .random(in: 0...alpha), .random(in: 0...alpha), alpha]
        }
        let context = try #require(CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    @Test func aBigPictureIsShrunkToFit() throws {
        let picture = try #require(ViewerPicture.prepared(from: noise(width: 1200, height: 900)))
        #expect(picture.count <= ViewerPicture.byteLimit)
        #expect(picture.starts(with: [0xFF, 0xD8, 0xFF]))
        let image = try #require(CGImageSourceCreateWithData(picture as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
        #expect(image.width == 256 && image.height == 192)
    }

    @Test func seeThroughPartsTurnWhite() throws {
        let picture = try #require(ViewerPicture.prepared(from: noise(width: 64, height: 64, alpha: 0)))
        let image = try #require(CGImageSourceCreateWithData(picture as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
        let bytes = try #require(image.dataProvider?.data as Data?)
        #expect(bytes[0] > 250)
    }

    @Test func otherFilesAreRefused() {
        #expect(ViewerPicture.prepared(from: Data("hello".utf8)) == nil)
    }
}

@MainActor
struct SpeechOutboxTests {
    private final class Hail {
        var log: [String] = []
    }

    private let hail = Hail()
    private let id = UUID()

    private func outbox(delay: Duration = .milliseconds(50)) -> SpeechOutbox {
        SpeechOutbox(delay: delay) { [hail] in hail.log.append("cancel \($0.count)") }
    }

    private func wait(for log: [String]) async throws {
        for _ in 0..<200 where hail.log != log { try await Task.sleep(for: .milliseconds(10)) }
        #expect(hail.log == log)
    }

    @Test func aMessageIsSentAfterTheDelay() async throws {
        let outbox = outbox()
        outbox.add(id) { [hail] in hail.log.append("send") }
        #expect(hail.log.isEmpty)
        try await wait(for: ["send"])
    }

    @Test func aMessageRemovedInTimeIsNeverSent() async throws {
        let outbox = outbox()
        outbox.add(id) { [hail] in hail.log.append("send") }
        await outbox.withdraw([id])
        try await Task.sleep(for: .milliseconds(200))
        #expect(hail.log.isEmpty)
    }

    @Test func aMessageRemovedWhileItIsSentIsCancelledAfterward() async throws {
        let outbox = outbox(delay: .zero)
        outbox.add(id) { [hail] in
            hail.log.append("send")
            try? await Task.sleep(for: .milliseconds(100))
            hail.log.append("received")
        }
        try await wait(for: ["send"])
        await outbox.withdraw([id])
        #expect(hail.log == ["send"])
        try await wait(for: ["send", "received", "cancel 1"])
    }

    @Test func onlyTheLatestSentMessagesAreCancelled() async throws {
        let outbox = outbox(delay: .zero)
        for _ in 0..<120 { outbox.add(UUID()) { [hail] in hail.log.append("send") } }
        try await wait(for: Array(repeating: "send", count: 120))
        await outbox.withdraw([UUID()])
        #expect(hail.log.count == 120)
        await outbox.withdrawAll()
        #expect(hail.log.last == "cancel 100")
    }
}

struct HailToolsTests {
    private actor Inbox {
        private(set) var calls: [(tool: String, arguments: [String: Value])] = []
        func add(_ tool: String, _ arguments: [String: Value]) { calls.append((tool, arguments)) }
    }

    private let inbox = Inbox()

    /// Answers like Hail, with the given tools.
    private func connect(tools: [String] = ["play_message", "cancel_messages", "list_voices"], problem: String? = nil) async throws -> HailTools {
        let server = Server(name: "hail", version: "1")
        for name in tools {
            await server.addTool(Tool(name: name, description: name, inputSchema: ["type": "object"])) { [inbox] arguments, _ in
                await inbox.add(name, arguments)
                if let problem { return CallTool.Result(content: [.text(problem)], isError: true) }
                let voices: Value? = name == "list_voices" ? ["voices": [["id": "zoey", "name": "Zoey", "group": "American"]]] : nil
                return CallTool.Result(content: [.text("Done.")], structuredContent: voices)
            }
        }
        let (clientSide, serverSide) = InMemoryTransport.makePair()
        try await server.start(transport: serverSide)
        let client = Client(name: "test", version: "1")
        _ = try await client.connect(transport: clientSide)
        return HailTools(client: client)
    }

    private let message = SpokenMessage(event(.cheer, amount: 5, words: "hi"), for: .cheer)

    @Test func anOlderHailIsRecognized() async throws {
        #expect(try await connect().areAvailable())
        #expect(try await !connect(tools: ["announce"]).areAvailable())
    }

    @Test func voicesAreRead() async throws {
        #expect(try await connect().voices().map(\.name) == ["Zoey"])
    }

    @Test func aMessageIsSentWithItsPicture() async throws {
        let id = UUID()
        try await connect().play(message, id: id, voice: "zoey", picture: Data([1, 2, 3]))
        let call = try #require(await inbox.calls.first)
        #expect(call.tool == "play_message")
        #expect(call.arguments == [
            "id": .string(id.uuidString), "title": "mossy_dev", "subtitle": "cheered 5 bits", "message": "mossy dev cheered 5 bits and says: hi",
            "voice": "zoey", "picture": "AQID"
        ])
    }

    @Test func whatIsMissingIsLeftOut() async throws {
        let plain = SpokenMessage(event(.hypeTrain, from: nil, "Started!"), for: .hypeTrain)
        try await connect().play(plain, id: UUID(), voice: nil, picture: nil)
        #expect(Set(try #require(await inbox.calls.first).arguments.keys) == ["id", "title", "message"])
    }

    @Test func messagesAreCancelledByTheirID() async throws {
        let ids = [UUID(), UUID()]
        try await connect().cancel(ids)
        #expect(await inbox.calls.first?.arguments == ["ids": .array(ids.map { .string($0.uuidString) })])
    }

    @Test func whatHailSaysIsPassedOn() async throws {
        let tools = try await connect(problem: "Too many messages are waiting.")
        await #expect(throws: HailError(errorDescription: "Too many messages are waiting.")) {
            try await tools.play(message, id: UUID(), voice: nil, picture: nil)
        }
    }
}
