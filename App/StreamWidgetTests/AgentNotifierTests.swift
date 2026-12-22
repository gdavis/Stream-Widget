import Foundation
@testable import StreamServer
import Testing

@MainActor
struct AgentNotifierTests {
    private final class Delivery: NotificationDelivery {
        var delivered: [AgentNotification] = []
        var prepared = 0

        func prepare() { prepared += 1 }
        func deliver(_ notification: AgentNotification) { delivered.append(notification) }
    }

    private let delivery = Delivery()
    private let defaults = UserDefaults(suiteName: UUID().uuidString)!

    private func notifier() -> AgentNotifier {
        AgentNotifier(delivery: delivery, defaults: defaults)
    }

    @Test func anAttentionRequestShowsWhoNeedsYouAndWhere() {
        notifier().needsAttention("Waiting on a decision", agent: "codex", project: "Website", hostApp: "com.openai.codex")
        #expect(delivery.delivered.map(\.title) == ["codex needs you"])
        #expect(delivery.delivered.map(\.subtitle) == ["Website"])
        #expect(delivery.delivered.map(\.body) == ["Waiting on a decision"])
        #expect(delivery.delivered.map(\.hostApp) == ["com.openai.codex"])
    }

    @Test func aFailedTaskReplacesItsEarlierNotification() {
        let id = UUID()
        let notifier = notifier()
        notifier.taskFailed("Search missed results", id: id, agent: "codex", project: nil, hostApp: nil)
        notifier.taskFailed("Search missed results", id: id, agent: "codex", project: nil, hostApp: nil)
        #expect(delivery.delivered.map(\.id) == [id.uuidString, id.uuidString])
        #expect(delivery.delivered.first?.title == "codex task failed")
    }

    @Test func eachAttentionRequestIsItsOwnNotification() {
        let notifier = notifier()
        notifier.needsAttention("One", agent: "claude", project: nil, hostApp: nil)
        notifier.needsAttention("Two", agent: "claude", project: nil, hostApp: nil)
        #expect(Set(delivery.delivered.map(\.id)).count == 2)
    }

    @Test func nothingIsPostedWhileTurnedOff() {
        let notifier = notifier()
        notifier.isEnabled = false
        notifier.needsAttention("Blocked", agent: "claude", project: nil, hostApp: nil)
        notifier.taskFailed("Failed", id: UUID(), agent: "claude", project: nil, hostApp: nil)
        notifier.prepare()
        #expect(delivery.delivered.isEmpty)
        #expect(delivery.prepared == 0)
    }

    @Test func theChoiceIsRememberedAndStartsOn() {
        #expect(notifier().isEnabled)
        notifier().isEnabled = false
        #expect(!notifier().isEnabled)
    }

    @Test func turningItOnAsksForPermission() {
        let notifier = notifier()
        notifier.isEnabled = false
        notifier.isEnabled = true
        #expect(delivery.prepared == 1)
    }
}
