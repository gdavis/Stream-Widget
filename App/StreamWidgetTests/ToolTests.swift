import MCP
import StreamEvents
@testable import StreamServer
import Testing

@MainActor
final class ToolTests {
    private var published: [StreamEvent] = []

    private func connect() async throws -> Client {
        let server = await Server.widget { [self] message, work in
            let event = StreamEvent(sessionID: .init(), source: .agent, work: work, message: message)
            published.append(event)
            return event
        }
        let (clientSide, serverSide) = InMemoryTransport.makePair()
        try await server.start(transport: serverSide)
        let client = Client(name: "test", version: "1")
        _ = try await client.connect(transport: clientSide)
        return client
    }

    @Test func agentsCanSendATypeOfWork() async throws {
        let client = try await connect()
        _ = try await client.callTool(name: "log_event", arguments: ["message": "Fixing the restore button", "type": "bug"])
        _ = try await client.callTool(name: "log_event", arguments: ["message": "No type"])
        #expect(published.map(\.work) == [.bug, nil])
        #expect(published.map(\.message) == ["Fixing the restore button", "No type"])
    }

    @Test(arguments: [
        ["message": "Hello", "type": "party"],
        ["message": "Hello", "type": 3],
        ["message": "Hello", "category": "community"],
        ["type": "bug"]
    ] as [[String: Value]])
    func anythingElseIsRejected(arguments: [String: Value]) async throws {
        let client = try await connect()
        let isError: Bool
        do { isError = try await client.callTool(name: "log_event", arguments: arguments).isError }
        catch { isError = true }
        #expect(isError)
        #expect(published.isEmpty)
    }
}
