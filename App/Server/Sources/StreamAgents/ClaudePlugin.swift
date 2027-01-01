import Foundation

/// A file in a plugin that only Stream Widget uses.
struct PluginFile: SetupFile {
    let url: URL
    let folder: URL
    let contents: String

    func change(for action: AgentConfiguration.Action) throws -> ConfigChange? {
        let before = try ConfigChange.read(url)
        let after = action == .install ? contents : nil
        return before == after ? nil : ConfigChange(url: url, before: before, after: after, folder: folder)
    }

    func executable() throws -> String? {
        ClaudeServers.entry(in: try ConfigChange.read(url))?["command"] as? String
    }

    /// Claude Code loads a plugin from here into every new session.
    static func claude(folder: URL, connection: AgentConnection) -> [PluginFile] {
        let plugin = folder.appending(path: "skills/stream-widget", directoryHint: .isDirectory)
        let arguments = connection.arguments.map(\.quoted).joined(separator: ", ")
        return [
            (".claude-plugin/plugin.json", """
            {
              "name": "stream-widget",
              "version": "1.0.0",
              "description": "Shows Claude's milestones on your live stream."
            }

            """),
            (".mcp.json", """
            {
              "\(ClaudeServers.key)": {
                "\(AgentConnection.serverName)": {
                  "command": \(connection.executable.quoted),
                  "args": [\(arguments)]
                }
              }
            }

            """),
            ("hooks/hooks.json", """
            {
              "hooks": {
                "\(AgentConnection.hookEvent)": [
                  {
                    "hooks": [
                      {
                        "type": "command",
                        "command": \(connection.hookCommand.quoted),
                        "timeout": \(AgentConnection.hookTimeout)
                      }
                    ]
                  }
                ]
              }
            }

            """)
        ].map { PluginFile(url: plugin.appending(path: $0), folder: plugin, contents: $1) }
    }
}

/// The server that `claude mcp add` put in Claude's settings before there was a plugin. Claude would connect to both, so it
/// goes whenever the plugin is added or removed.
struct OldClaudeEntry: SetupFile {
    let url: URL

    func change(for action: AgentConfiguration.Action) throws -> ConfigChange? {
        guard let before = try ConfigChange.read(url), ClaudeServers.entry(in: before) != nil else { return nil }
        var text = JSONText(before)
        do {
            try text.remove([ClaudeServers.key, AgentConnection.serverName])
            guard ClaudeServers.others(in: text.text) == ClaudeServers.others(in: before), ClaudeServers.entry(in: text.text) == nil else {
                throw CocoaError(.fileReadCorruptFile)
            }
        } catch {
            throw ConfigError.unsupportedLayout(url.lastPathComponent)
        }
        return ConfigChange(url: url, before: before, after: text.text)
    }

    func executable() throws -> String? {
        ClaudeServers.entry(in: try ConfigChange.read(url))?["command"] as? String
    }
}

/// Reads the list of servers, which Claude writes the same way in its settings and in a plugin.
private enum ClaudeServers {
    static let key = "mcpServers"

    static func entry(in text: String?) -> [String: Any]? {
        (parsed(text)?[key] as? [String: Any])?[AgentConnection.serverName] as? [String: Any]
    }

    static func others(in text: String) -> NSDictionary? {
        guard var config = parsed(text) else { return nil }
        var servers = config[key] as? [String: Any]
        servers?[AgentConnection.serverName] = nil
        config[key] = servers
        return config as NSDictionary
    }

    private static func parsed(_ text: String?) -> [String: Any]? {
        text.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
    }
}
