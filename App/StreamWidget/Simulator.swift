import Observation
import StreamEvents

/// Sends sample events to the widget in a test session, which is never saved.
@MainActor
@Observable
final class Simulator {
    struct Sample {
        let source: StreamEvent.Source
        var author: String?
        var kind = StreamEvent.Kind.milestone
        let message: String
        var style: EventStyle { EventStyle(source: source, author: author) }
    }

    static let senders: [EventStyle] = [.me, .claude, .codex, .twitch, .build, .git]
    private static let samples = [
        Sample(source: .git, message: "Checked out feature/session-log"),
        Sample(source: .agent, author: "claude", message: "Started on the compact layout"),
        Sample(source: .build, message: "Build succeeded in 3.2s"),
        Sample(source: .twitch, author: "pixelpilot", kind: .follow, message: "pixelpilot followed"),
        Sample(source: .agent, author: "codex", message: "Found why the timestamps were drifting"),
        Sample(source: .manual, message: "Taking five, back soon"),
        Sample(source: .agent, author: "claude", message: "Finished the compact layout, and it now adapts to narrow windows without cutting off longer messages"),
        Sample(source: .twitch, author: "devclub", kind: .raid, message: "devclub raided with 42 viewers"),
        Sample(source: .build, message: "12 tests passed"),
        Sample(source: .agent, author: "codex", message: "Updated timestamp formatting"),
        Sample(source: .git, message: "Committed the new session log"),
        Sample(source: .twitch, author: "bytewave", kind: .subscription, message: "bytewave subscribed for 6 months"),
        Sample(source: .manual, message: "Next up: the settings page")
    ]

    var interval = 2
    private(set) var isStreaming = false
    @ObservationIgnored private let events: EventManager
    @ObservationIgnored private let widget: WidgetController
    @ObservationIgnored private var position = 0
    @ObservationIgnored private var task: Task<Void, Never>?

    init(events: EventManager, widget: WidgetController) {
        self.events = events
        self.widget = widget
    }

    func send(from sender: EventStyle? = nil) {
        guard !events.isLive else { return }
        if events.session == nil {
            events.startSession(isSimulated: true)
            widget.show()
        }
        let upcoming = (0..<Self.samples.count).map { (position + $0) % Self.samples.count }
        guard let index = upcoming.first(where: { sender == nil || Self.samples[$0].style == sender }) else { return }
        position = index + 1
        let sample = Self.samples[index]
        _ = try? events.add(sample.message, source: sample.source, author: sample.author, kind: sample.kind)
    }

    func startStreaming() {
        guard task == nil, !events.isLive else { return }
        isStreaming = true
        task = Task { [weak self] in
            while !Task.isCancelled, let interval = self?.interval {
                self?.send()
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    func stopStreaming() {
        task?.cancel()
        task = nil
        isStreaming = false
    }
}
