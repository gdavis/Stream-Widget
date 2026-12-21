import Foundation
import StreamEvents
import Testing

struct TopSupporterTests {
    private let session = UUID()

    private func event(_ kind: StreamEvent.Kind, from author: String?, _ message: String, isHidden: Bool = false) -> StreamEvent {
        StreamEvent(sessionID: session, source: .twitch, author: author, kind: kind, message: message, isHidden: isHidden)
    }

    private func gift(_ count: Int, from author: String) -> StreamEvent {
        event(.giftedSubscription, from: author, "\(author) is gifting \(count) Tier 1 Subs to the community!")
    }

    private func cheer(_ bits: Int, from author: String) -> StreamEvent {
        event(.cheer, from: author, "\(author) cheered \(bits) \(bits == 1 ? "bit" : "bits") “hi”")
    }

    private func donation(_ amount: String, from author: String) -> StreamEvent {
        event(.charity, from: author, "\(author) donated \(amount) to the local food bank")
    }

    @Test func nobodySupportingMeansNoOne() {
        let events = [event(.chat, from: "bytewave", "hello"), event(.follow, from: "nightowl", "nightowl followed")]
        #expect(TopSupporter(events: events) == nil)
        #expect(TopSupporter(events: []) == nil)
    }

    @Test func theLatestSubIsThankedWhenNobodyGaveMoney() {
        let events = [event(.subscription, from: "nightowl", "nightowl subscribed"), event(.subscription, from: "bytewave", "bytewave subscribed")]
        #expect(TopSupporter(events: events) == .init(title: .subscriber, name: "bytewave"))
    }

    @Test func gifterTotalsCountEveryGiftInABatchAndAcrossBatches() {
        let events = [
            gift(5, from: "devclub"),
            event(.giftedSubscription, from: "pixelpilot", "pixelpilot gifted a Tier 1 sub to mossy_dev!"),
            gift(2, from: "pixelpilot"),
            gift(3, from: "devclub")
        ]
        #expect(TopSupporter(events: events) == .init(title: .gifter, name: "devclub", giftCount: 8))
    }

    @Test func theTopGifterShowsEverySubTheyGave() {
        let events = [gift(5, from: "devclub"), cheer(100, from: "pixelpilot"), event(.giftedSubscription, from: "devclub", "devclub gifted a Tier 1 sub to mossy_dev!")]
        #expect(TopSupporter(events: events)?.giftCount == 6)
        #expect(TopSupporter(events: [cheer(100, from: "pixelpilot")])?.giftCount == nil)
    }

    @Test func theTopDonatorShowsEverythingTheyGave() {
        let events = [cheer(250, from: "pixelpilot"), donation("$5.00", from: "mossy_dev"), cheer(300, from: "pixelpilot")]
        #expect(TopSupporter(events: events) == .init(title: .donator, name: "pixelpilot", donatedCents: 550))
        #expect(TopSupporter(events: [gift(1, from: "devclub")])?.donatedCents == nil)
    }

    @Test func aGiftOutranksTheLatestSub() {
        let events = [gift(1, from: "devclub"), event(.subscription, from: "nightowl", "nightowl subscribed")]
        #expect(TopSupporter(events: events) == .init(title: .gifter, name: "devclub", giftCount: 1))
    }

    @Test func bitsAreWorthOneCentEach() {
        #expect(TopSupporter(events: [cheer(100, from: "pixelpilot"), cheer(250, from: "bytewave")]) == .init(title: .donator, name: "bytewave", donatedCents: 250))
        #expect(TopSupporter(events: [cheer(100, from: "pixelpilot"), cheer(150, from: "pixelpilot"), cheer(200, from: "bytewave")]) == .init(title: .donator, name: "pixelpilot", donatedCents: 250))
    }

    @Test func aSubIsWorthSixDollarsAgainstBits() {
        #expect(TopSupporter(events: [gift(1, from: "devclub"), cheer(599, from: "pixelpilot")])?.name == "devclub")
        #expect(TopSupporter(events: [gift(1, from: "devclub"), cheer(601, from: "pixelpilot")]) == .init(title: .donator, name: "pixelpilot", donatedCents: 601))
    }

    @Test func charityDonationsCompareByTheirAmount() {
        #expect(TopSupporter(events: [donation("$5.00", from: "mossy_dev"), cheer(400, from: "pixelpilot")]) == .init(title: .donator, name: "mossy_dev", donatedCents: 500))
        #expect(TopSupporter(events: [donation("$1,250.50", from: "mossy_dev"), gift(100, from: "devclub")]) == .init(title: .donator, name: "mossy_dev", donatedCents: 125050))
    }

    @Test func aTieGoesToWhoeverGaveMostRecently() {
        #expect(TopSupporter(events: [cheer(600, from: "pixelpilot"), gift(1, from: "devclub")]) == .init(title: .gifter, name: "devclub", giftCount: 1))
        #expect(TopSupporter(events: [gift(1, from: "devclub"), cheer(600, from: "pixelpilot")]) == .init(title: .donator, name: "pixelpilot", donatedCents: 600))
        #expect(TopSupporter(events: [gift(2, from: "devclub"), gift(2, from: "pixelpilot")])?.name == "pixelpilot")
        #expect(TopSupporter(events: [cheer(300, from: "pixelpilot"), cheer(300, from: "bytewave"), cheer(300, from: "pixelpilot"), cheer(300, from: "bytewave")])?.name == "bytewave")
    }

    @Test func givingMoreOverTakesTheSpotEvenWithoutBeingLatest() {
        #expect(TopSupporter(events: [gift(5, from: "devclub"), gift(1, from: "pixelpilot")])?.name == "devclub")
    }

    @Test func hiddenEventsAndEventsWithoutAViewerDontCount() {
        let events = [
            event(.giftedSubscription, from: "devclub", "devclub is gifting 50 Tier 1 Subs to the community!", isHidden: true),
            event(.cheer, from: nil, "Someone cheered 5000 bits"),
            cheer(100, from: "pixelpilot")
        ]
        #expect(TopSupporter(events: events) == .init(title: .donator, name: "pixelpilot", donatedCents: 100))
    }

    @Test func amountsThatCantBeReadAreWorthNothing() {
        let events = [event(.cheer, from: "pixelpilot", "pixelpilot cheered a lot"), event(.charity, from: "mossy_dev", "mossy_dev donated generously")]
        #expect(TopSupporter(events: events) == nil)
    }

    @Test(arguments: [("devclub is gifting 5 Tier 1 Subs to the community!", 5), ("pixelpilot gifted a Tier 1 sub to mossy_dev!", 1), ("devclub is gifting 0 Tier 1 Subs", 1), ("devclub is gifting 99999999999999999999999 Tier 1 Subs", 1)])
    func giftedSubCountsComeFromTwitchsWording(message: String, count: Int) {
        #expect(event(.giftedSubscription, from: "x", message).giftedSubCount == count)
    }

    @MainActor
    @Test func theManagerKeepsTheTopSupporterCurrent() throws {
        let manager = EventManager()
        manager.startSession()
        #expect(manager.topSupporter == nil)
        let sub = try manager.add("nightowl subscribed", source: .twitch, author: "nightowl", kind: .subscription)
        #expect(manager.topSupporter == .init(title: .subscriber, name: "nightowl"))
        let gift = try manager.add("devclub is gifting 5 Tier 1 Subs", source: .twitch, author: "devclub", kind: .giftedSubscription)
        #expect(manager.topSupporter == .init(title: .gifter, name: "devclub", giftCount: 5))
        manager.hide([gift.id])
        #expect(manager.topSupporter == .init(title: .subscriber, name: "nightowl"))
        manager.hide([sub.id])
        #expect(manager.topSupporter == nil)
    }
}
