import Foundation
import StreamEvents
import Testing

struct StreamEventTests {
    private func event(_ kind: StreamEvent.Kind, _ message: String) -> StreamEvent {
        StreamEvent(sessionID: UUID(), source: .twitch, author: "nightowl", kind: kind, message: message)
    }

    @Test(arguments: [
        (StreamEvent.Kind.subscription, "nightowl subscribed at Tier 1. “Great stream!”", "nightowl subscribed at Tier 1.", "“Great stream!”" as String?),
        (.cheer, "nightowl cheered 100 bits “she said “hi””", "nightowl cheered 100 bits", "“she said “hi””"),
        (.subscription, "nightowl subscribed at Tier 1.", "nightowl subscribed at Tier 1.", nil),
        (.reward, "nightowl redeemed Say “hello”", "nightowl redeemed Say “hello”", nil),
        (.chat, "I said “hello”", "I said “hello”", nil)
    ])
    func notesAreSeparateFromHeadlines(kind: StreamEvent.Kind, message: String, headline: String, note: String?) {
        let event = event(kind, message)
        #expect(event.headline == headline)
        #expect(event.note == note)
    }

    @Test(arguments: [
        (StreamEvent.Kind.subscription, "nightowl subscribed with Prime.", true),
        (.subscription, "nightowl subscribed at Tier 1. “better than with Prime”", false),
        (.chat, "subscribed with Prime", false)
    ])
    func primeSubsAreRecognized(kind: StreamEvent.Kind, message: String, isPrime: Bool) {
        #expect(event(kind, message).isPrimeSubscription == isPrime)
    }
}
