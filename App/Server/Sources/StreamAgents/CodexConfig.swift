import Foundation

/// Codex's settings, which it shares with the user and other apps.
struct CodexConfig: SetupFile {
    private static let serversKey = "mcp_servers"
    private static let server = [serversKey, AgentConnection.serverName]
    private static let hook = ["hooks", AgentConnection.hookEvent]

    let url: URL
    let connection: AgentConnection

    func change(for action: AgentConfiguration.Action) throws -> ConfigChange? {
        let before = try ConfigChange.read(url)
        var config = TOMLText(before ?? "")
        let original = try parsed(config)
        do {
            switch action {
            case .install: try install(in: &config)
            case .remove:
                config.removeTables { $0.starts(with: Self.server) }
                try removeHook(from: &config)
            }
            let result = try config.parsed()
            let isComplete = switch action {
            case .install: hasCurrentServer(in: result) && hasCurrentHook(in: result)
            case .remove: server(in: result) == nil && !hooks(in: result).contains(where: AgentConnection.isHook)
            }
            guard isComplete, others(in: result) == others(in: original) else { throw CocoaError(.fileReadCorruptFile) }
        } catch {
            throw ConfigError.unsupportedLayout(url.lastPathComponent)
        }
        return config.text == before ?? "" ? nil : ConfigChange(url: url, before: before, after: config.text)
    }

    func executable() throws -> String? {
        server(in: try parsed(TOMLText(ConfigChange.read(url) ?? "")))?["command"] as? String
    }

    private func parsed(_ config: TOMLText) throws -> [String: Any] {
        do {
            return try config.parsed()
        } catch {
            throw ConfigError.unreadable(url.lastPathComponent)
        }
    }

    private func install(in config: inout TOMLText) throws {
        if try !hasCurrentServer(in: config.parsed()) {
            // switching to another copy keeps the user's approvals for each tool
            let tools = Self.server + ["tools"]
            config.removeTables { $0.starts(with: Self.server) && !$0.starts(with: tools) }
            try config.append([
                "[\(Self.server.joined(separator: "."))]",
                "command = \(connection.executable.quoted)",
                "args = [\(connection.arguments.map(\.quoted).joined(separator: ", "))]"
            ], in: [Self.serversKey])
        }
        if try !hasCurrentHook(in: config.parsed()) {
            try removeHook(from: &config)
            let event = Self.hook.joined(separator: ".")
            try config.append([
                "[[\(event)]]",
                "[[\(event).hooks]]",
                #"type = "command""#,
                "command = \(connection.hookCommand.quoted)",
                "timeout = \(AgentConnection.hookTimeout)"
            ], in: Self.hook)
        }
    }

    private func removeHook(from config: inout TOMLText) throws {
        try config.removeEntries(of: Self.hook, in: "hooks") { AgentConnection.isHook(command: $0["command"] as? String) }
    }

    private func server(in config: [String: Any]) -> [String: Any]? {
        (config[Self.serversKey] as? [String: Any])?[AgentConnection.serverName] as? [String: Any]
    }

    /// Settings that the user has added to the server don't matter.
    private func hasCurrentServer(in config: [String: Any]) -> Bool {
        let server = server(in: config)
        return server?["command"] as? String == connection.executable && server?["args"] as? [String] == connection.arguments
    }

    private func hasCurrentHook(in config: [String: Any]) -> Bool {
        hooks(in: config).filter(AgentConnection.isHook) == [connection.hookCommand]
    }

    /// The commands that run with each message.
    private func hooks(in config: [String: Any]) -> [String] {
        groups(in: config).flatMap { $0["hooks"] as? [[String: Any]] ?? [] }.compactMap { $0["command"] as? String }
    }

    private func groups(in config: [String: Any]) -> [[String: Any]] {
        (config["hooks"] as? [String: Any])?[AgentConnection.hookEvent] as? [[String: Any]] ?? []
    }

    /// Everything that isn't Stream Widget's. Leaves out empty containers, because removing its entries can empty them.
    private func others(in config: [String: Any]) -> NSDictionary {
        var config = config
        if var servers = config[Self.serversKey] as? [String: Any] {
            servers[AgentConnection.serverName] = nil
            config[Self.serversKey] = servers.isEmpty ? nil : servers
        }
        if var events = config["hooks"] as? [String: Any], events[AgentConnection.hookEvent] is [[String: Any]] {
            let others = groups(in: config).compactMap { group -> [String: Any]? in
                guard let handlers = group["hooks"] as? [[String: Any]] else { return group }
                let kept = handlers.filter { !AgentConnection.isHook(command: $0["command"] as? String) }
                return kept.isEmpty ? nil : group.merging(["hooks": kept]) { $1 }
            }
            events[AgentConnection.hookEvent] = others.isEmpty ? nil : others
            config["hooks"] = events.isEmpty ? nil : events
        }
        return config as NSDictionary
    }
}
