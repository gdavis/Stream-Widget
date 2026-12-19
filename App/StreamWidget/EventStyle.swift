import StreamEvents
import SwiftUI

/// How an event's source looks in the widget and the app.
enum EventStyle: Hashable {
    case me, claude, codex, agent(String?), build, git, chat, twitch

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
        case .twitch: "heart.fill"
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
        case .twitch: .pink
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
        case .twitch: kind == .chat ? .chat : .twitch
        }
    }

    /// Viewers go by their own name, and everything else by its source.
    var sender: String { category == .community ? author ?? style.name : style.name }
}

extension StreamEvent.Category {
    var title: LocalizedStringKey {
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

    var title: LocalizedStringKey {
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
