# VaporMCP

Open `VaporMCP.xcodeproj` and run **VaporMCP** on **My Mac** with Swift 6.4 and macOS 27 or later. The app launches its dashboard, pop-out widget and local HTTP server together. The [server package](Server/Package.swift) pins Vapor 5.0.0-beta.7 and Swift MCP SDK 1.0.0.

The target signs with the project's development team and stores approved clients in the Keychain. Building it needs access to that team.

## Connect a client

This prototype is kept for reference. The project files for [Codex](../../.codex/config.toml) and [Claude Code](../../.mcp.json) connect to the Stream Widget app in `App` instead, and both apps use port 8787. To test this one, quit Stream Widget, start VaporMCP, wait for **Listening**, then replace the client’s helper command with the one from **Client Access → Copy Helper Command**.

The app asks before a new client can connect. Choose **Always Allow** to remember it, **Allow Once** to allow one connection, or **Deny**. If the client stops waiting while the prompt is open, choose an option and reconnect. A late **Allow Once** works for the next 2 minutes. Review or remove clients in **Client Access**.

Any other client must support Streamable HTTP and a command that supplies request headers. [MCP authentication](../../Documentation/MCP-Authentication.md) covers the design, its limits and the test checklist.

## Verify the connection

1. Wait for **Listening**. Ask Codex to list the tools on `stream_widget` and call `greet` with your name. The reply stays in the conversation.
2. Ask Codex to call `log_event` with “Connected the stream widget to Vapor 5.” Check that both windows show it once. The [reporting rules](../../AGENTS.md) apply during a stream or milestone reporting session.
3. Connect a second client, close the first, then publish again. **Sessions** lists client-reported names for initialized MCP sessions. Clients that disconnect without deleting their session may remain listed for about 30 minutes. Stateless requests have no session to list.
4. **Clear** empties both views. **Stop Server** ends connections and leaves the feed intact. After **Start Server**, reconnect clients as needed. Restarting the app clears the feed and issues new tokens. Saved approvals remain.
5. For OBS, use **Window Capture** and choose **[VaporMCP] Stream Widget — Session Log**. This app has a different process name from the earlier WindowCapture prototype, so select it once. Drag the interior to move, or drag an edge to resize.

The dashboard holds the last 200 milestones in memory. The widget shows the latest rows that fit, drawn from the last 40. The server validates the shape and length of each message. The agent chooses what is safe to publish. No conversation transcript, chat feed or raw request body is displayed.

The earlier [stdio prototype](../MCPIntegration/) remains separate. This app never reads or tails its log.
