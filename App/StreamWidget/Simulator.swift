import Observation
import StreamEvents
import StreamServer

/// Sends sample events to the widget in a test session, which is never saved.
@MainActor
@Observable
final class Simulator {
    /// A type of message the simulator can send. Types with several samples take turns.
    struct Choice: Hashable {
        let name: String
        let style: EventStyle
    }

    private struct Sample {
        let choice: Choice
        let source: StreamEvent.Source
        var author: String?
        var project: String?
        var kind = StreamEvent.Kind.milestone
        var work: StreamEvent.Work?
        var chat: ChatDetails?
        var details = EventDetails()
        var result: Result?
        let message: String

        /// How a task ends.
        struct Result {
            let status: StreamEvent.Status
            let message: String
        }

        static func project(
            _ style: EventStyle, _ source: StreamEvent.Source, author: String? = nil, project: String? = nil, work: StreamEvent.Work? = nil,
            _ message: String
        ) -> Self {
            Self(
                choice: Choice(name: style.name.capitalized, style: style), source: source, author: author, project: project, work: work,
                message: message
            )
        }

        static func task(
            _ name: String, author: String, project: String, work: StreamEvent.Work, _ message: String, result: Result
        ) -> Self {
            Self(
                choice: Choice(name: name, style: .agent(nil)), source: .agent, author: author, project: project, kind: .task, work: work,
                result: result, message: message
            )
        }

        static func chat(_ name: String = "Chat message", from author: String, details: ChatDetails? = nil, _ message: String) -> Self {
            Self(choice: Choice(name: name, style: .chat), source: .twitch, author: author, kind: .chat, chat: details, message: message)
        }

        static func twitch(
            _ name: String, _ kind: StreamEvent.Kind, from author: String? = nil, details: EventDetails = EventDetails(), _ message: String
        ) -> Self {
            Self(choice: Choice(name: name, style: .twitch(kind)), source: .twitch, author: author, kind: kind, details: details, message: message)
        }
    }

    static let chatPerMilestone = 4
    private static let taskLength = Duration.seconds(8)
    static let projectChoices = choices { $0.source != .twitch }
    static let communityChoices = choices { $0.source == .twitch }
    private static let samples: [Sample] = [
        .project(.claude, .agent, author: "claude", project: "Stream-Widget", work: .feature, "Building the two-pane widget layout"),
        .project(.git, .git, project: "Stream-Widget", "1 commit to feature/session-log"),
        .task(
            "Task that finishes", author: "claude", project: "Stream-Widget", work: .bug, "Fixing the restore button",
            result: .init(status: .completed, message: "Fixed the restore button")
        ),
        .project(.codex, .agent, author: "codex", project: "Website", work: .bug, "Fixing timestamps that drift after midnight"),
        .project(.me, .manual, "Taking five, back soon"),
        .project(.build, .build, project: "Stream-Widget", "Build failed with 2 errors"),
        .project(.claude, .agent, author: "claude", project: "Stream-Widget", work: .test, "Finished the layout tests, which now cover narrow windows and messages that wrap onto several lines"),
        .project(.codex, .agent, author: "codex", project: "Website", work: .refactor, "Simplifying how messages are stored"),
        .project(.me, .manual, work: .design, "Next up: the settings page"),
        .project(.build, .build, project: "Stream-Widget", "Build fixed"),
        .project(.git, .git, project: "Stream-Widget", "3 commits to main"),
        .task(
            "Task that fails", author: "codex", project: "Website", work: .performance, "Speeding up the history search",
            result: .init(status: .failed, message: "The faster history search missed some messages")
        ),
        .chat(from: "pixelpilot", details: ChatDetails(color: "#1E90FF", role: .subscriber, badges: ["subscriber/0"]), "hey, just got here! what are we building?"),
        .chat(from: "bytewave", "that layout looks so clean"),
        .twitch("Cheer", .cheer, from: "pixelpilot", details: .init(amount: 100, words: "keep it up!"), "pixelpilot cheered 100 bits “keep it up!”"),
        .twitch("Cheer that chooses a voice", .cheer, from: "devclub", details: .init(amount: 1000, words: "voiceRussell Hey, this message is in Russell's voice!"), "devclub cheered 1000 bits “voiceRussell Hey, this message is in Russell's voice!”"),
        .chat(from: "mossy_dev", "is this SwiftUI or AppKit? I tried something similar last year and gave up on the window handling"),
        .chat("Highlighted message", from: "mossy_dev", details: ChatDetails(isHighlighted: true), "can you show how the window handling works?"),
        .chat(from: "devclub", details: ChatDetails(color: "#0000FF", emotes: [.init(id: "425618", start: 0, end: 2)]), "LUL"),
        .chat("Animated emote", from: "bytewave", details: ChatDetails(emotes: [0, 10, 20].map { .init(id: "emotesv2_dcd06b30a5c24f6eb871e8f5edbd44f7", start: $0, end: $0 + 8) }), "DinoDance DinoDance DinoDance all green"),
        .chat("Wall of text", from: "mossy_dev", "so I tried the same thing on my own project last week and the list kept redrawing every single row whenever a new message came in. it took me way too long to work out why: the whole stack was laid out again on every frame, even the rows you couldn't see. moving to a collection view fixed most of it, but then the scroll position jumped around whenever something new arrived. did you run into that too, and how did you keep it in place? also, will you share the code when it's done? I'd love to read"),
        .twitch("Follow", .follow, from: "nightowl", "nightowl is now following!"),
        .twitch("Several follows", .follow, from: "mossy_dev", "mossy_dev and 4 others are now following!"),
        .twitch("Raid", .raid, from: "devclub", details: .init(amount: 42), "devclub has raided with 42 viewers!"),
        .chat(from: "nightowl", details: ChatDetails(color: "#FF69B4", role: .moderator, badges: ["moderator/1"]), "raid hype!!"),
        .chat(from: "bytewave", "tests passing on the first try, suspicious"),
        .twitch("Sub", .subscription, from: "nightowl", "nightowl subscribed with Prime."),
        .twitch("Resub with a note", .subscription, from: "bytewave", details: .init(amount: 6, words: "Great stream, keep it up!"), "bytewave subscribed at Tier 1. They've subscribed for 6 months! “Great stream, keep it up!”"),
        .twitch("Gifted sub", .giftedSubscription, from: "pixelpilot", details: .init(amount: 1), "pixelpilot gifted a Tier 1 sub to mossy_dev!"),
        .twitch("Several gifted subs", .giftedSubscription, from: "devclub", details: .init(amount: 5), "devclub is gifting 5 Tier 1 Subs to the community! They've gifted a total of 20 in the channel!"),
        .twitch("Gift bomb of 10", .giftedSubscription, from: "devclub", details: .init(amount: 10), "devclub is gifting 10 Tier 1 Subs to the community! They've gifted a total of 30 in the channel!"),
        .twitch("Gift bomb of 50", .giftedSubscription, from: "nightowl", details: .init(amount: 50), "nightowl is gifting 50 Tier 1 Subs to the community! They've gifted a total of 50 in the channel!"),
        .twitch("Gift bomb of 100", .giftedSubscription, from: "pixelpilot", details: .init(amount: 100), "pixelpilot is gifting 100 Tier 1 Subs to the community! They've gifted a total of 120 in the channel!"),
        .twitch("Hype train start", .hypeTrain, "A hype train has started!"),
        .twitch("Channel point reward", .reward, from: "nightowl", details: .init(amount: 500, reward: "Pick the next song", words: "something with a lot of synths"), "nightowl redeemed Pick the next song"),
        .twitch("Power-up", .powerUp, from: "devclub", details: .init(amount: 50), "devclub used On-Screen Celebration for 50 bits"),
        .twitch("Hype train end", .hypeTrain, "The hype train reached level 3!"),
        .twitch("Poll result", .poll, "Poll “Tabs or spaces?”: Tabs won with 12 votes"),
        .twitch("Prediction result", .prediction, "Prediction “Will the tests pass?”: Yes won"),
        .twitch("Charity donation", .charity, from: "mossy_dev", details: .init(amount: 5), "mossy_dev donated $5.00 to the local food bank"),
        .twitch("Goal reached", .goal, "Goal reached: 100 followers")
    ]

    private static func choices(where matches: (Sample) -> Bool) -> [Choice] {
        samples.filter(matches).reduce(into: []) { choices, sample in
            if !choices.contains(sample.choice) { choices.append(sample.choice) }
        }
    }

    var interval = 2
    var postsNotifications = false
    private(set) var isStreaming = false
    @ObservationIgnored private let events: EventManager
    @ObservationIgnored private let widget: WidgetController
    @ObservationIgnored private let notifier: AgentNotifier
    @ObservationIgnored private var queue = samples
    @ObservationIgnored private var task: Task<Void, Never>?

    init(events: EventManager, widget: WidgetController, notifier: AgentNotifier) {
        self.events = events
        self.widget = widget
        self.notifier = notifier
    }

    func sendAttention() {
        guard postsNotifications else { return }
        notifier.needsAttention("Waiting on your decision about the history search", agent: "codex", project: "Website", hostApp: nil)
    }

    func send(_ choice: Choice) {
        send { $0.choice == choice }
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
        let event = try? events.add(
            sample.message, source: sample.source, author: sample.author, project: sample.project, kind: sample.kind, work: sample.work, chat: sample.chat,
            details: sample.details, status: sample.result == nil ? nil : .active
        )
        guard let event, let result = sample.result else { return }
        Task { [weak self, events] in
            try? await Task.sleep(for: Self.taskLength)
            guard let finished = try? events.update(event.id, message: result.message, status: result.status),
                  finished.status == .failed, self?.postsNotifications == true else { return }
            self?.notifier.taskFailed(
                finished.message, id: finished.id, agent: sample.author ?? "agent", project: sample.project, hostApp: nil
            )
        }
    }
}
