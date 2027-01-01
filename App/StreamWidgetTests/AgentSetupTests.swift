import Foundation
@testable import StreamAgents
import Testing

final class AgentSetupTests {
    private static let debug = "/Users/me/Library/Developer/Xcode/DerivedData/StreamWidget-abc/Build/Products/Debug/StreamWidget.app/Contents/MacOS/StreamWidget"
    private static let release = "/Applications/StreamWidget.app/Contents/MacOS/StreamWidget"
    private static let hook = "cat '/Users/me/Library/Application Support/Stream Widget/live-session-reminder.txt' 2>/dev/null || true"

    private let home = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory).resolvingSymlinksInPath()
    private var claude: AgentConfiguration { .claude(home: home, connection: connection(Self.release)) }
    private var codex: AgentConfiguration { .codex(home: home, connection: connection(Self.release)) }
    private var backups: ConfigBackups { ConfigBackups(folder: home.appending(path: "Backups")) }

    init() throws {
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: home)
    }

    private func connection(_ executable: String) -> AgentConnection {
        AgentConnection(
            executable: executable, arguments: ["--mcp-stdio"],
            reminder: URL(filePath: "/Users/me/Library/Application Support/Stream Widget/live-session-reminder.txt")
        )
    }

    private func write(_ text: String, to path: String) throws {
        let url = home.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    private func read(_ path: String) throws -> String {
        try String(contentsOf: home.appending(path: path), encoding: .utf8)
    }

    private func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: home.appending(path: path).path)
    }

    private func permissions(_ url: URL) throws -> Int? {
        try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
    }

    private func perform(_ action: AgentConfiguration.Action, on agent: AgentConfiguration) throws {
        try backups.apply(agent.changes(for: action), to: agent.name)
    }

    // MARK: - Any agent

    @Test func installingAndRemovingChangesTheStatus() throws {
        for (agent, folder) in [(claude, ".claude"), (codex, ".codex")] {
            #expect(try agent.status() == .notFound)
            try FileManager.default.createDirectory(at: home.appending(path: folder), withIntermediateDirectories: true)
            #expect(try agent.status() == .notInstalled)
            try perform(.install, on: agent)
            #expect(try agent.status() == .installed)
            try perform(.remove, on: agent)
            #expect(try agent.status() == .notInstalled)
        }
    }

    @Test func anotherCopyTakesOverOnlyWhenItsInstalled() throws {
        try write("", to: ".codex/config.toml")
        try write("{}", to: ".claude.json")
        for (other, agent) in zip(AgentConfiguration.all(home: home, connection: connection(Self.debug)), [claude, codex]) {
            try perform(.install, on: other)
            #expect(try agent.status() == .elsewhere(AppCopy(executable: Self.debug)))
            try perform(.install, on: agent)
            #expect(try agent.status() == .installed)
            #expect(try other.status() == .elsewhere(AppCopy(executable: Self.release)))
        }
        #expect(try !read(".codex/config.toml").contains("DerivedData"))
    }

    @Test(arguments: [
        (debug, "the Debug build"),
        (release, "the copy in Applications"),
        ("/Volumes/Apps/StreamWidget.app/Contents/MacOS/StreamWidget", "the copy in /Volumes/Apps")
    ])
    func copiesHaveNamesThatTellThemApart(executable: String, name: String) {
        #expect(AppCopy(executable: executable).name == name)
    }

    // MARK: - Claude Code

    private func json(_ path: String) throws -> NSDictionary {
        try #require(JSONSerialization.jsonObject(with: Data(read(path).utf8)) as? NSDictionary)
    }

    @Test func thePluginHasTheServerAndTheReminder() throws {
        try write("{}", to: ".claude/settings.json")
        try write("{}", to: ".claude/skills/mine/SKILL.md")
        try perform(.install, on: claude)
        #expect(try json(".claude/skills/stream-widget/.claude-plugin/plugin.json")["name"] as? String == "stream-widget")
        #expect(try json(".claude/skills/stream-widget/.mcp.json") == [
            "mcpServers": ["stream_widget": ["command": Self.release, "args": ["--mcp-stdio"]]]
        ])
        #expect(try json(".claude/skills/stream-widget/hooks/hooks.json") == [
            "hooks": ["UserPromptSubmit": [["hooks": [["type": "command", "command": Self.hook, "timeout": 5]]]]]
        ])
        #expect(try read(".claude/settings.json") == "{}")
        #expect(try permissions(home.appending(path: ".claude/skills/stream-widget/.mcp.json")) == 0o600)
        try perform(.remove, on: claude)
        #expect(!exists(".claude/skills/stream-widget"))
        #expect(exists(".claude/skills/mine/SKILL.md"))
    }

    @Test(arguments: [
        ("{\n  \"a\": 0.1,\n  \"mcpServers\": {\n    \"b\": {\"command\": \"}\\\"\"},\n    ENTRY\n  },\n  \"c\": [1, {}]\n}\n",
         "{\n  \"a\": 0.1,\n  \"mcpServers\": {\n    \"b\": {\"command\": \"}\\\"\"}\n  },\n  \"c\": [1, {}]\n}\n"),
        ("{\"mcpServers\": {ENTRY, \"b\": {}}}", "{\"mcpServers\": {\"b\": {}}}"),
        ("{\"mcpServers\": {\n  ENTRY\n}, \"z\": null}", "{\"mcpServers\": {}, \"z\": null}")
    ])
    func anOldClaudeEntryIsReplacedByThePlugin(text: String, expected: String) throws {
        let entry = #""stream_widget": {"type": "stdio", "command": "\#(Self.debug)", "args": ["--mcp-stdio"], "env": {}}"#
        try write(text.replacing("ENTRY", with: entry), to: ".claude.json")
        #expect(try claude.status() == .elsewhere(AppCopy(executable: Self.debug)))
        try perform(.install, on: claude)
        #expect(try claude.status() == .installed)
        #expect(try read(".claude.json") == expected)
    }

    @Test func profilesAreFoundByTheSettingsClaudeKeepsInThem() throws {
        try write("{}", to: ".claude-work/.claude.json")
        try write("{}", to: ".claude-personal/.claude.json")
        try write("{}", to: ".claude-notes/settings.json")
        try write("{}", to: ".claude-backup.json")
        #expect(AgentConfiguration.all(home: home, connection: connection(Self.release)).map(\.name) == [
            "Claude Code", "Claude Code (personal)", "Claude Code (work)", "Codex"
        ])
    }

    @Test func eachProfileIsSetUpOnItsOwn() throws {
        let entry = #"{"mcpServers": {"stream_widget": {"type": "http", "url": "http://127.0.0.1:8787/mcp"}}}"#
        for path in [".claude.json", ".claude-personal/.claude.json", ".claude-work/.claude.json"] { try write(entry, to: path) }
        let agents = AgentConfiguration.all(home: home, connection: connection(Self.release))
        let personal = try #require(agents.first { $0.id == "claude-personal" })
        try perform(.install, on: personal)
        #expect(try personal.status() == .installed)
        #expect(exists(".claude-personal/skills/stream-widget/.mcp.json"))
        #expect(try json(".claude-personal/.claude.json") == ["mcpServers": [:]])
        for other in [".claude", ".claude-work"] { #expect(!exists("\(other)/skills")) }
        for path in [".claude.json", ".claude-work/.claude.json"] { #expect(try read(path) == entry) }
    }

    @Test func accessEndsWithTheLastProfile() throws {
        try write("{}", to: ".claude-personal/.claude.json")
        let agents = AgentConfiguration.all(home: home, connection: connection(Self.release))
        let personal = try #require(agents.first { $0.id == "claude-personal" })
        for agent in agents { try perform(.install, on: agent) }
        #expect(try !personal.isLastProfile(in: agents))
        #expect(try codex.isLastProfile(in: agents))
        try perform(.remove, on: claude)
        #expect(try personal.isLastProfile(in: agents))
    }

    // MARK: - Codex

    private static let codexConfig = """
    # my settings
    model = "gpt-5"

    [mcp_servers."github"]
    url = "https://example.com/mcp" # keep

    [[hooks.UserPromptSubmit]]
    [[hooks.UserPromptSubmit.hooks]]
    type = "command"
    command = "log"

    # trust
    [hooks.state."/Users/me/.codex/config.toml:stop:0:0"]
    trusted_hash = "sha256:1"
    since = 2026-12-01T10:00:00Z

    """

    @Test func removingFromCodexRestoresTheOriginalFile() throws {
        try write(Self.codexConfig, to: ".codex/config.toml")
        try perform(.install, on: codex)
        #expect(try read(".codex/config.toml") == Self.codexConfig + """

        [mcp_servers.stream_widget]
        command = "\(Self.release)"
        args = ["--mcp-stdio"]

        [[hooks.UserPromptSubmit]]
        [[hooks.UserPromptSubmit.hooks]]
        type = "command"
        command = "\(Self.hook)"
        timeout = 5

        """)
        try perform(.remove, on: codex)
        #expect(try read(".codex/config.toml") == Self.codexConfig)
    }

    @Test func switchingCopiesInCodexKeepsToolApprovals() throws {
        try write("""
        [mcp_servers.stream_widget]
        command = "\(Self.debug)"
        args = ["--mcp-stdio"]

        [mcp_servers.stream_widget.tools.start_task]
        approval_mode = "approve"

        [tui]
        theme = "dark"

        """, to: ".codex/config.toml")
        try perform(.install, on: codex)
        #expect(try codex.status() == .installed)
        let config = try read(".codex/config.toml")
        #expect(config.contains("[mcp_servers.stream_widget.tools.start_task]\napproval_mode = \"approve\""))
        #expect(!config.contains(Self.debug))
        try perform(.remove, on: codex)
        #expect(try read(".codex/config.toml").trimmingCharacters(in: .newlines) == "[tui]\ntheme = \"dark\"")
    }

    @Test func aCodexSetupThatConnectsByURLIsReplaced() throws {
        try write("""
        [mcp_servers.stream_widget]
        url = "http://127.0.0.1:8787/mcp"
        http_headers_helper = "\(Self.debug) --mcp-headers"

        """, to: ".codex/config.toml")
        #expect(try codex.status() == .outdated)
        try perform(.install, on: codex)
        #expect(try codex.status() == .installed)
        #expect(try !read(".codex/config.toml").contains("http_headers_helper"))
    }

    @Test(arguments: [
        #"hooks = { UserPromptSubmit = [{ hooks = [{ type = "command", command = "log" }] }] }"#,
        "[hooks]\nUserPromptSubmit = [{ hooks = [{ type = \"command\", command = \"log\" }] }]",
        #"mcp_servers = { github = { url = "https://example.com/mcp" } }"#,
        "notes = \"\"\"\n[mcp_servers.stream_widget]\n\"\"\""
    ])
    func codexSettingsThatCantBeEditedSafelyAreLeftAlone(text: String) throws {
        try write(text, to: ".codex/config.toml")
        #expect(throws: ConfigError.unsupportedLayout("config.toml")) { try self.codex.changes(for: .install) }
        #expect(try read(".codex/config.toml") == text)
    }

    @Test func invalidTOMLIsLeftAlone() throws {
        try write("model = \n", to: ".codex/config.toml")
        #expect(throws: ConfigError.unreadable("config.toml")) { try self.codex.status() }
    }

    // MARK: - Files

    @Test func backupsArePrivateAndLimited() throws {
        try write("model = \"gpt-5\"\n", to: ".codex/config.toml")
        for _ in 0..<4 {
            try perform(.install, on: codex)
            try perform(.remove, on: codex)
        }
        let saved = try FileManager.default.contentsOfDirectory(at: backups.folder, includingPropertiesForKeys: nil)
        #expect(saved.count == 5)
        for backup in saved {
            #expect(try permissions(backup) == 0o700)
            #expect(try permissions(backup.appending(path: "config.toml")) == 0o600)
        }
    }

    @Test func aFileThatChangedSinceThePreviewIsLeftAlone() throws {
        try write("model = \"gpt-5\"\n", to: ".codex/config.toml")
        let changes = try codex.changes(for: .install)
        try write("model = \"gpt-6\"\n", to: ".codex/config.toml")
        #expect(throws: ConfigError.changed("config.toml")) { try self.backups.apply(changes, to: "Codex") }
        #expect(try read(".codex/config.toml") == "model = \"gpt-6\"\n")
    }

    @Test func linksAndPermissionsAreKept() throws {
        try write("model = \"gpt-5\"\n", to: "dotfiles/config.toml")
        try FileManager.default.createDirectory(at: home.appending(path: ".codex"), withIntermediateDirectories: true)
        let target = home.appending(path: "dotfiles/config.toml")
        let link = home.appending(path: ".codex/config.toml")
        try FileManager.default.setAttributes([.posixPermissions: 0o640], ofItemAtPath: target.path)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        try perform(.install, on: codex)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == target.path)
        #expect(try read("dotfiles/config.toml").contains(Self.release))
        #expect(try permissions(target) == 0o640)
    }
}
