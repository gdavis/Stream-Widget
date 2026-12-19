import Observation
import StreamEvents

/// Sends sample events to the widget in a test session, which is never saved.
@MainActor
@Observable
final class Simulator {
    private struct Sample {
        let style: EventStyle
        let source: StreamEvent.Source
        var author: String?
        var kind = StreamEvent.Kind.milestone
        var work: StreamEvent.Work?
        var chat: ChatDetails?
        let message: String
    }

    static let senders: [EventStyle] = [.me, .claude, .codex, .build, .git, .chat, .twitch]
    static let chatPerMilestone = 4
    private static let samples = [
        Sample(style: .claude, source: .agent, author: "claude", work: .feature, message: "Building the two-pane widget layout"),
        Sample(style: .git, source: .git, message: "Checked out feature/session-log"),
        Sample(style: .codex, source: .agent, author: "codex", work: .bug, message: "Fixing timestamps that drift after midnight"),
        Sample(style: .me, source: .manual, message: "Taking five, back soon"),
        Sample(style: .build, source: .build, message: "Build succeeded in 3.2s"),
        Sample(style: .claude, source: .agent, author: "claude", work: .test, message: "Finished the layout tests, which now cover narrow windows and messages that wrap onto several lines"),
        Sample(style: .codex, source: .agent, author: "codex", work: .refactor, message: "Simplifying how messages are stored"),
        Sample(style: .me, source: .manual, work: .design, message: "Next up: the settings page"),
        Sample(style: .git, source: .git, message: "Committed the new session log"),
        Sample(style: .chat, source: .twitch, author: "pixelpilot", kind: .chat, chat: ChatDetails(color: "#1E90FF", role: .subscriber), message: "hey, just got here! what are we building?"),
        Sample(style: .chat, source: .twitch, author: "bytewave", kind: .chat, message: "that layout looks so clean"),
        Sample(style: .twitch, source: .twitch, author: "pixelpilot", kind: .cheer, message: "pixelpilot cheered 100 bits “keep it up!”"),
        Sample(style: .chat, source: .twitch, author: "mossy_dev", kind: .chat, message: "is this SwiftUI or AppKit? I tried something similar last year and gave up on the window handling"),
        Sample(style: .chat, source: .twitch, author: "devclub", kind: .chat, chat: ChatDetails(color: "#0000FF", emotes: [.init(id: "425618", start: 0, end: 2)]), message: "LUL"),
        Sample(style: .twitch, source: .twitch, author: "devclub", kind: .raid, message: "devclub raided with 42 viewers"),
        Sample(style: .chat, source: .twitch, author: "nightowl", kind: .chat, chat: ChatDetails(color: "#FF69B4", role: .moderator), message: "raid hype!!"),
        Sample(style: .chat, source: .twitch, author: "bytewave", kind: .chat, message: "tests passing on the first try, suspicious"),
        Sample(style: .twitch, source: .twitch, author: "bytewave", kind: .subscription, message: "bytewave subscribed at Tier 1. They've subscribed for 6 months!")
    ]

    var interval = 2
    private(set) var isStreaming = false
    @ObservationIgnored private let events: EventManager
    @ObservationIgnored private let widget: WidgetController
    @ObservationIgnored private var queue = samples
    @ObservationIgnored private var task: Task<Void, Never>?

    init(events: EventManager, widget: WidgetController) {
        self.events = events
        self.widget = widget
    }

    func send(from sender: EventStyle) {
        send { $0.style == sender }
    }

    func startStreaming() {
        guard task == nil, !events.isLive else { return }
        isStreaming = true
        task = Task { [weak self] in
            var count = 0
            while !Task.isCancelled, let interval = self?.interval {
                if count.isMultiple(of: Self.chatPerMilestone) { self?.send { $0.source != .twitch } }
                self?.send { $0.source == .twitch }
                count += 1
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    func stopStreaming() {
        task?.cancel()
        task = nil
        isStreaming = false
    }

    private func send(where matches: (Sample) -> Bool) {
        guard !events.isLive, let index = queue.firstIndex(where: matches) else { return }
        if events.session == nil {
            events.startSession(isSimulated: true)
            widget.show()
        }
        let sample = queue.remove(at: index)
        queue.append(sample)
        _ = try? events.add(sample.message, source: sample.source, author: sample.author, kind: sample.kind, work: sample.work, chat: sample.chat)
    }
}
