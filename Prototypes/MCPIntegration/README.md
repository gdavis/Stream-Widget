# Stream widget MCP prototype

This Swift executable uses the [official MCP Swift SDK 1.0](https://blog.modelcontextprotocol.io/posts/swift-sdk-tier-1/) over stdio. Codex starts it as a local process. There is no HTTP listener or connection to OBS.

This prototype is kept for reference. The [project configuration](../../.codex/config.toml) connects to the Stream Widget app in `App` instead.

## Run with Codex

Use macOS 15 or later and Swift 6.2.3 or later. From the repository root, build the server.

```sh
swift build --package-path Prototypes/MCPIntegration --disable-keychain --disable-netrc
```

Add this entry to your Codex configuration, replacing both paths with the absolute path to this folder. The separate name keeps it from overriding the app’s entry. Remove the entry when you finish testing.

```toml
[mcp_servers.stream_widget_stdio]
command = "/path/to/Prototypes/MCPIntegration/.build/debug/StreamWidgetMCP"
cwd = "/path/to/Prototypes/MCPIntegration"
```

Check the entry with `codex mcp get stream_widget_stdio`, then open a fresh Codex session. Start another session after rebuilding the executable. The `mcp get` command checks only the configuration. Use a tool call to verify the connection.

1. Ask Codex to list the tools on `stream_widget_stdio`. Expect `greet` and `log_event`.
2. Ask “Use greet on stream_widget_stdio to say hello to Grant.” Expect `Hello, Grant!` without a log entry.
3. Ask “Use stream_widget_stdio to log one milestone saying the purchase window update is complete.” Expect a timestamp and a single public message.
4. Watch subsequent milestones from the repository root.

```sh
tail -f Prototypes/MCPIntegration/milestones.log
```

The log is created on the first successful event. It is local, ignored by Git and appended to across launches. Each entry contains a UTC timestamp and the supplied message.

## Reporting boundaries

For automatic reporting, tell Codex to start a milestone reporting test for the session. The [reporting rules](../../AGENTS.md) guide which events to send. The agent chooses the summary. The server accepts a single string field per call, rejects blank or multiline input, and limits `name` to 80 characters and `message` to 160. It does not detect sensitive content in an otherwise valid message. Treat every message sent to `log_event` as public.
