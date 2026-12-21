import Foundation
import MCP
import StreamEvents
@testable import StreamServer
import Testing

@MainActor
final class ToolTests {
    private let manager = EventManager()
    private let alerts = Alerts()

    @MainActor
    private final class Alerts {
        var sent: [[String?]] = []
    }

    private func connect() async throws -> Client {
        manager.startSession()
        let server = await Server.widget(
            perform: { [manager] action in
                try await MainActor.run {
                    switch action {
                    case .log(let message, let work, let project):
                        try manager.publish(message, work: work, project: project, from: "claude")
                    case .startTask(let message, let work, let project):
                        try manager.publish(message, work: work, project: project, isTask: true, from: "claude")
                    case .updateTask(let id, let message, let status): try manager.updateTask(id, message: message, status: status, from: "claude")
                    }
                }
            },
            alert: { [alerts] message, project in
                await MainActor.run { alerts.sent.append([message, project]) }
            }
        )
        let (clientSide, serverSide) = InMemoryTransport.makePair()
        try await server.start(transport: serverSide)
        let client = Client(name: "test", version: "1")
        _ = try await client.connect(transport: clientSide)
        return client
    }

    @Test func needingAttentionAlertsTheUserWithoutPublishing() async throws {
        let client = try await connect()
        _ = try await client.callTool(name: "needs_attention", arguments: ["message": "Waiting on a decision", "project": "Stream-Widget"])
        _ = try await client.callTool(name: "needs_attention", arguments: ["message": "No project"])
        #expect(alerts.sent == [["Waiting on a decision", "Stream-Widget"], ["No project", nil]])
        #expect(manager.events.isEmpty)
    }

    @Test(arguments: [
        [:],
        ["message": ""],
        ["message": "Blocked", "type": "bug"],
        ["message": "Two\nlines"],
        ["message": "Blocked", "project": ""]
    ] as [[String: Value]])
    func badAttentionRequestsAlertNoOne(arguments: [String: Value]) async throws {
        let client = try await connect()
        #expect(await isRejected("needs_attention", arguments, by: client))
        #expect(alerts.sent.isEmpty)
    }

    @Test func agentsCanSendATypeOfWork() async throws {
        let client = try await connect()
        _ = try await client.callTool(name: "log_event", arguments: ["message": "Fixing the restore button", "type": "bug"])
        _ = try await client.callTool(name: "log_event", arguments: ["message": "No type"])
        #expect(manager.events.map(\.work) == [.bug, nil])
        #expect(manager.events.map(\.message) == ["Fixing the restore button", "No type"])
    }

    @Test func agentsCanNameTheirProject() async throws {
        let client = try await connect()
        _ = try await client.callTool(name: "log_event", arguments: ["message": "Fixing the restore button", "project": "Stream-Widget"])
        _ = try await client.callTool(name: "start_task", arguments: ["message": "Building the settings page", "project": "Stream-Widget"])
        _ = try await client.callTool(name: "log_event", arguments: ["message": "No project"])
        #expect(manager.events.map(\.project) == ["Stream-Widget", "Stream-Widget", nil])
    }

    @Test func aTaskCanBeUpdatedWithTheIDItReturns() async throws {
        let client = try await connect()
        let started = try await client.callTool(name: "start_task", arguments: ["message": "Fixing the restore button", "type": "bug"])
        guard case .text(let text, _, _) = started.content.first else { return #expect(Bool(false)) }
        let id = try #require(manager.events.first?.id.uuidString)
        #expect(text.contains(id))
        #expect(manager.events.map(\.status) == [.active])

        _ = try await client.callTool(name: "update_task", arguments: ["id": .string(id), "message": "Fixed it", "status": "completed"])
        #expect(manager.events.map(\.message) == ["Fixed it"])
        #expect(manager.events.map(\.status) == [.completed])
        #expect(manager.events.map(\.work) == [.bug])
    }

    @Test(arguments: [
        ["message": "Changed"],
        ["id": "1", "message": "Changed"],
        [:],
        ["status": "paused"],
        ["message": "Changed", "type": "bug"]
    ] as [[String: Value]])
    func badTaskUpdatesChangeNothing(arguments: [String: Value]) async throws {
        let client = try await connect()
        let task = try manager.publish("Building", isTask: true, from: "claude")
        var arguments = arguments
        if arguments["message"] == nil || arguments["type"] != nil { arguments["id"] = .string(task.id.uuidString) }
        #expect(await isRejected("update_task", arguments, by: client))
        #expect(manager.events == [task])
    }

    @Test func tasksStopWhenTheirAgentDisconnects() async throws {
        manager.startSession()
        let router = try await SessionRouter { [manager] action in
            guard case .startTask(let message, let work, let project) = action else { throw CancellationError() }
            return try manager.publish(message, work: work, project: project, isTask: true, from: "claude")
        } alert: { _, _ in
        } report: { [manager] event in
            if case .abandoned(let tasks) = event { manager.abandon(tasks) }
        }
        var headers = [("Accept", "application/json, text/event-stream"), ("Content-Type", "application/json")]
        func send(_ method: String = "POST", _ body: String = "") async throws -> HTTPResponse {
            let response = try await router.handle(HTTPRequest(method: method, headerFields: headers, body: Data(body.utf8), path: "/mcp"))
            if case .stream(let events) = response.body { for try await _ in events {} }
            return response
        }
        let started = try await send("POST", """
            {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": \
            {"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "test", "version": "1"}}}
            """)
        headers.append((HTTPHeaderName.sessionID, try #require(started.headers[HTTPHeaderName.sessionID])))
        headers.append(("MCP-Protocol-Version", "2025-06-18"))
        _ = try await send("POST", #"{"jsonrpc": "2.0", "method": "notifications/initialized"}"#)
        _ = try await send("POST", """
            {"jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": {"name": "start_task", "arguments": {"message": "Building"}}}
            """)
        #expect(manager.events.map(\.status) == [.active])
        #expect(try await send("DELETE").statusCode == 200)
        #expect(manager.events.map(\.status) == [nil])
        await router.shutdown()
    }

    private func isRejected(_ tool: String, _ arguments: [String: Value], by client: Client) async -> Bool {
        do { return try await client.callTool(name: tool, arguments: arguments).isError }
        catch { return true }
    }

    @Test(arguments: [
        ["message": "Hello", "type": "party"],
        ["message": "Hello", "type": 3],
        ["message": "Hello", "category": "community"],
        ["message": "Hello", "project": "Stream\nWidget"],
        ["message": "Hello", "project": 3],
        ["type": "bug"]
    ] as [[String: Value]])
    func anythingElseIsRejected(arguments: [String: Value]) async throws {
        let client = try await connect()
        #expect(await isRejected("log_event", arguments, by: client))
        #expect(manager.events.isEmpty)
    }
}
