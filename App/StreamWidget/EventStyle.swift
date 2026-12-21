import StreamEvents
import SwiftUI

/// How an event looks in the widget and the app, from its source or the type of Twitch activity.
enum EventStyle: Hashable {
    case me, claude, codex, agent(String?), build, git, chat, twitch(StreamEvent.Kind)

    var name: String {
        switch self {
        case .me: "me"
        case .claude: "claude"
        case .codex: "codex"
        case .agent(let name): name ?? "agent"
        case .build: "build"
        case .git: "git"
        case .chat: "chat"
        case .twitch: "twitch"
        }
    }

    var icon: String {
        switch self {
        case .me: "person.fill"
        case .claude: "sparkle"
        case .codex: "curlybraces"
        case .agent: "terminal"
        case .build: "hammer.fill"
        case .git: "arrow.triangle.branch"
        case .chat: "bubble.left.fill"
        case .twitch(let kind): kind.icon
        }
    }

    var color: Color {
        switch self {
        case .me: .yellow
        case .claude: Color(red: 0.91, green: 0.52, blue: 0.4)
        case .codex: .indigo
        case .agent: .mint
        case .build: .orange
        case .git: .cyan
        case .chat: .purple
        case .twitch(let kind): kind.color
        }
    }
}

extension StreamEvent {
    var style: EventStyle {
        switch source {
        case .agent:
            switch author?.lowercased() {
            case let name? where name.hasPrefix("claude"): .claude
            case let name? where name.hasPrefix("codex"): .codex
            default: .agent(author)
            }
        case .manual: .me
        case .build: .build
        case .git: .git
        case .twitch: kind == .chat ? .chat : .twitch(kind)
        }
    }

    /// Viewers go by their own name, and everything else by its source.
    var sender: String { category == .community ? author ?? style.name : style.name }

    /// The sender and the project the event is about, for lists in the app.
    var origin: String { project.map { "\(sender) · \($0)" } ?? sender }
}

private extension StreamEvent.Kind {
    var icon: String {
        switch self {
        case .milestone, .task, .chat, .follow: "heart.fill"
        case .subscription: "star.fill"
        case .giftedSubscription: "gift.fill"
        case .raid: "person.3.fill"
        case .cheer: "diamond.fill"
        case .reward: "ticket.fill"
        case .powerUp: "bolt.fill"
        case .hypeTrain: "tram.fill"
        case .charity: "heart.circle.fill"
        case .goal: "flag.fill"
        case .poll: "chart.bar.fill"
        case .prediction: "sparkles"
        }
    }

    var color: Color {
        switch self {
        case .milestone, .task, .chat, .follow: .pink
        case .subscription, .giftedSubscription: Color(red: 0.72, green: 0.55, blue: 1)
        case .raid: .orange
        case .cheer, .powerUp: .cyan
        case .reward: .green
        case .hypeTrain: .yellow
        case .charity: .red
        case .goal, .poll, .prediction: .blue
        }
    }
}

extension StreamEvent.Category {
    var title: String {
        switch self {
        case .project: "Project"
        case .community: "Community"
        }
    }
}

extension StreamEvent.Work {
    /// Matches the Gitmoji used for commits.
    var emoji: String {
        switch self {
        case .feature: "✨"
        case .bug: "🐛"
        case .refactor: "♻️"
        case .design: "💄"
        case .test: "✅"
        case .docs: "📝"
        case .performance: "⚡️"
        case .setup: "🔧"
        }
    }

    var title: String {
        switch self {
        case .feature: "Feature"
        case .bug: "Bug"
        case .refactor: "Refactor"
        case .design: "Design"
        case .test: "Tests"
        case .docs: "Docs"
        case .performance: "Performance"
        case .setup: "Setup"
        }
    }
}

/// The type of work when it's known, otherwise the source.
struct EventIcon: View {
    let event: StreamEvent

    var body: some View {
        if let work = event.work {
            Text(work.emoji).accessibilityLabel(work.title)
        } else {
            Image(systemName: event.style.icon).foregroundStyle(event.style.color)
        }
    }
}

extension StreamEvent.Status {
    var color: Color {
        switch self {
        case .active: .cyan
        case .completed: .green
        case .failed: .red
        }
    }
}

/// How a task is going, such as “done in 12m”. Other events show nothing.
struct TaskStatus: View {
    let event: StreamEvent

    private var duration: String? {
        event.finishedAt.map { finishedAt in
            let duration = Duration.seconds(finishedAt.timeIntervalSince(event.timestamp))
            let units: Set<Duration.UnitsFormatStyle.Unit> = duration < .seconds(60) ? [.seconds] : [.hours, .minutes]
            return duration.formatted(.units(allowed: units, width: .narrow))
        }
    }

    private func label(for status: StreamEvent.Status) -> String {
        switch status {
        case .active: "working"
        case .completed: duration.map { "done in \($0)" } ?? "done"
        case .failed: "failed"
        }
    }

    var body: some View {
        if let status = event.status {
            Text(label(for: status)).foregroundStyle(status.color)
        }
    }
}
