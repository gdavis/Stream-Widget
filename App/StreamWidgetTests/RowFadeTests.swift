import Foundation
import StreamEvents
import Testing

struct RowFadeTests {
    private let arrival = Date(timeIntervalSinceReferenceDate: 0)
    private let fade = RowFade(delay: 120)

    private func event(status: StreamEvent.Status? = nil, finishedAfter: TimeInterval? = nil) -> StreamEvent {
        StreamEvent(
            sessionID: UUID(), timestamp: arrival, source: .agent, message: "Add widget fading", status: status,
            finishedAt: finishedAfter.map(arrival.addingTimeInterval)
        )
    }

    @Test func aRowFadesAfterItsDelay() {
        #expect(fade.date(for: event()) == arrival.addingTimeInterval(120))
    }

    @Test func nothingFadesWithoutADelay() {
        #expect(RowFade().date(for: event()) == nil)
    }

    @Test func aWorkingTaskStaysUntilItFinishes() {
        #expect(fade.date(for: event(status: .active)) == nil)
        #expect(fade.date(for: event(status: .completed, finishedAfter: 600)) == arrival.addingTimeInterval(720))
        #expect(fade.date(for: event(status: .failed, finishedAfter: 600)) == arrival.addingTimeInterval(720))
    }

    @Test func aChangeRestartsTheRowsTime() {
        #expect(fade.date(for: event(), changedAt: arrival.addingTimeInterval(300)) == arrival.addingTimeInterval(420))
    }

    @Test func aRestartGivesEveryRowItsFullTimeAgain() {
        let restarted = RowFade(delay: 30, restartedAt: arrival.addingTimeInterval(1000))
        #expect(restarted.date(for: event()) == arrival.addingTimeInterval(1030))
        #expect(restarted.date(for: event(), changedAt: arrival.addingTimeInterval(2000)) == arrival.addingTimeInterval(2030))
    }
}
