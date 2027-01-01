import Foundation

/// Connects a copy of Stream Widget to a coding agent, by adding a plugin or editing the agent's own settings.
public struct AgentConfiguration: Identifiable, Sendable {
    public enum Status: Equatable, Sendable {
        case notFound, notInstalled, installed
        /// Only partly set up, or set up by another version.
        case outdated
        /// Set up with another copy of the app.
        case elsewhere(AppCopy)
    }

    public enum Action: Sendable {
        case install, remove
    }

    public let id: String
    public let name: String
    /// What the user has to do once it's added.
    public let nextStep: String
    let connection: AgentConnection
    /// The agent is on this Mac if any of these exist.
    let traces: [URL]
    let files: [any SetupFile]

    public func status() throws -> Status {
        guard traces.contains(where: { FileManager.default.fileExists(atPath: $0.path) }) else { return .notFound }
        if try changes(for: .install).isEmpty { return .installed }
        if try changes(for: .remove).isEmpty { return .notInstalled }
        guard let executable = try files.lazy.compactMap({ try $0.executable() }).first, executable != connection.executable else {
            return .outdated
        }
        return .elsewhere(AppCopy(executable: executable))
    }

    /// The edits that an action would make. Files that wouldn't change are left out.
    public func changes(for action: Action) throws -> [ConfigChange] {
        try files.compactMap { try $0.change(for: action) }
    }
}

extension AgentConfiguration {
    public static func all(home: URL, connection: AgentConnection) -> [AgentConfiguration] {
        [.claude(home: home, connection: connection), .codex(home: home, connection: connection)]
    }

    static func claude(home: URL, connection: AgentConnection) -> AgentConfiguration {
        let folder = home.appending(path: ".claude", directoryHint: .isDirectory)
        let settings = home.appending(path: ".claude.json")
        return AgentConfiguration(
            id: "claude", name: "Claude Code",
            nextStep: "Start a new session. If Stream Widget asks for access, choose Always Allow.",
            connection: connection, traces: [folder, settings],
            files: PluginFile.claude(folder: folder, connection: connection) + [OldClaudeEntry(url: settings)]
        )
    }

    static func codex(home: URL, connection: AgentConnection) -> AgentConfiguration {
        let folder = home.appending(path: ".codex", directoryHint: .isDirectory)
        return AgentConfiguration(
            id: "codex", name: "Codex",
            nextStep: "Start a new session, then use /hooks to trust the reminder. If Stream Widget asks for access, choose Always Allow.",
            connection: connection, traces: [folder],
            files: [CodexConfig(url: folder.appending(path: "config.toml"), connection: connection)]
        )
    }
}

/// How an agent reaches a copy of Stream Widget.
public struct AgentConnection: Sendable {
    static let serverName = "stream_widget"
    static let hookEvent = "UserPromptSubmit"
    static let hookTimeout = 5

    public let executable: String
    public let arguments: [String]
    /// Prints the live session's reminder, or nothing.
    let hookCommand: String

    /// - Parameter reminder: The file that exists only while a session is live.
    public init(executable: String, arguments: [String], reminder: URL) {
        self.executable = executable
        self.arguments = arguments
        hookCommand = "cat '\(reminder.path.replacing("'", with: #"'\''"#))' 2>/dev/null || true"
    }

    static func isHook(command: String?) -> Bool {
        command?.contains("live-session-reminder.txt") == true
    }
}
