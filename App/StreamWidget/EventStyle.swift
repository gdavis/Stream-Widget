import StreamEvents
import SwiftUI

/// How an event's sender looks in the widget and the app.
enum EventStyle: Hashable {
    case me, claude, codex, agent(String?), twitch, build, git

    init(source: StreamEvent.Source, author: String?) {
        switch source {
        case .agent:
            switch author?.lowercased() {
            case let name? where name.hasPrefix("claude"): self = .claude
            case let name? where name.hasPrefix("codex"): self = .codex
            default: self = .agent(author)
            }
        case .manual: self = .me
        case .twitch: self = .twitch
        case .build: self = .build
        case .git: self = .git
        }
    }

    var name: String {
        switch self {
        case .me: "me"
        case .claude: "claude"
        case .codex: "codex"
        case .agent(let name): name ?? "agent"
        case .twitch: "twitch"
        case .build: "build"
        case .git: "git"
        }
    }

    var icon: String {
        switch self {
        case .me: "person.fill"
        case .claude: "sparkle"
        case .codex: "curlybraces"
        case .agent: "terminal"
        case .twitch: "heart.fill"
        case .build: "hammer.fill"
        case .git: "arrow.triangle.branch"
        }
    }

    var color: Color {
        switch self {
        case .me: .yellow
        case .claude: Color(red: 0.91, green: 0.52, blue: 0.4)
        case .codex: .indigo
        case .agent: .mint
        case .twitch: .pink
        case .build: .orange
        case .git: .cyan
        }
    }
}

extension StreamEvent {
    var style: EventStyle { EventStyle(source: source, author: author) }
}
