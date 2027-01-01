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
    /// What the agent's app calls itself when it connects. Every profile of an agent has the same one.
    public let client: String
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

    /// Whether none of the agent's other profiles are set up, so nothing needs its access once this one is removed.
    public func isLastProfile(in agents: [AgentConfiguration]) throws -> Bool {
        try !agents.contains { try $0.client == client && $0.id != id && !$0.changes(for: .remove).isEmpty }
    }
}

extension AgentConfiguration {
    public static func all(home: URL, connection: AgentConnection) -> [AgentConfiguration] {
        [.claude(home: home, connection: connection)]
            + claudeProfiles(home: home, connection: connection)
            + [.codex(home: home, connection: connection)]
    }

    static func claude(home: URL, connection: AgentConnection) -> AgentConfiguration {
        claude(
            id: "claude", name: "Claude Code", folder: home.appending(path: ".claude", directoryHint: .isDirectory),
            settings: home.appending(path: ".claude.json"), connection: connection
        )
    }

    /// The folders that Claude has used through `CLAUDE_CONFIG_DIR`, which an app opened from Finder can't read.
    private static func claudeProfiles(home: URL, connection: AgentConnection) -> [AgentConfiguration] {
        let prefix = ".claude-"
        let names = (try? FileManager.default.contentsOfDirectory(atPath: home.path)) ?? []
        return names.filter { $0.hasPrefix(prefix) }.sorted().compactMap { name in
            let folder = home.appending(path: name, directoryHint: .isDirectory)
            let settings = folder.appending(path: ".claude.json")
            guard FileManager.default.fileExists(atPath: settings.path) else { return nil }
            return claude(
                id: String(name.dropFirst()), name: "Claude Code (\(name.dropFirst(prefix.count)))",
                folder: folder, settings: settings, connection: connection
            )
        }
    }

    private static func claude(id: String, name: String, folder: URL, settings: URL, connection: AgentConnection) -> AgentConfiguration {
        AgentConfiguration(
            id: id, client: "claude", name: name,
            nextStep: "Start a new session. If Stream Widget asks for access, choose Always Allow.",
            connection: connection, traces: [folder, settings],
            files: PluginFile.claude(folder: folder, connection: connection) + [OldClaudeEntry(url: settings)]
        )
    }

    static func codex(home: URL, connection: AgentConnection) -> AgentConfiguration {
        let folder = home.appending(path: ".codex", directoryHint: .isDirectory)
        return AgentConfiguration(
            id: "codex", client: "codex", name: "Codex",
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
