import Foundation
import MCP
import StreamEvents

typealias ActionHandler = @Sendable (AgentAction) async throws -> StreamEvent

extension Server {
    static func widget(perform: @escaping ActionHandler) async -> Server {
        let server = Server(name: "stream-widget", version: "0.3.0")
        await server.addTool(
            Tool(
                name: "greet",
                description: "Test the connection by greeting someone. This does not publish an event.",
                inputSchema: [
                    "type": "object",
                    "properties": ["name": ["type": "string", "minLength": 1, "maxLength": 80]],
                    "required": ["name"],
                    "additionalProperties": false
                ]
            )
        ) { arguments, _ in
            let name = try singleLine(arguments, key: "name", limit: 80)
            return .text("Hello, \(name)!")
        }
        await server.addTool(
            Tool(
                name: "log_event",
                description: """
                    Publish one short, public development milestone on the live stream. \
                    Use start_task instead for work you'll finish later. \
                    Set type to the kind of work it's about, and leave it out if none fits. \
                    Never include prompts, transcripts, commands, code, personal details or secrets.
                    """,
                inputSchema: messageSchema
            )
        ) { arguments, _ in
            let (message, work) = try message(arguments)
            let event = try await perform(.log(message, work))
            return .text("\(event.timestamp.ISO8601Format())  \(event.message)")
        }
        await server.addTool(
            Tool(
                name: "start_task",
                description: """
                    Show a task you're starting on the live stream, marked as in progress. \
                    Returns its id. Call update_task with that id when it's completed or failed. \
                    Set type to the kind of work it's about, and leave it out if none fits. \
                    Never include prompts, transcripts, commands, code, personal details or secrets.
                    """,
                inputSchema: messageSchema
            )
        ) { arguments, _ in
            let (message, work) = try message(arguments)
            let event = try await perform(.startTask(message, work))
            return .text("Started task \(event.id.uuidString). Call update_task with this id when it's completed or failed.")
        }
        await server.addTool(
            Tool(
                name: "update_task",
                description: """
                    Update a task you started with start_task. \
                    Set status when it's completed or failed, and message to replace its text, such as with the result. \
                    Never include prompts, transcripts, commands, code, personal details or secrets.
                    """,
                inputSchema: [
                    "type": "object",
                    "properties": [
                        "id": ["type": "string", "format": "uuid"],
                        "message": messageProperty,
                        "status": ["type": "string", "enum": choices(StreamEvent.Status.self)]
                    ],
                    "required": ["id"],
                    "additionalProperties": false
                ]
            )
        ) { arguments, _ in
            var arguments = arguments
            guard let id = arguments.removeValue(forKey: "id")?.stringValue.flatMap({ UUID(uuidString: $0) }) else {
                throw MCPError.invalidParams("Set id to the one start_task returned.")
            }
            let status = try arguments.removeValue(forKey: "status").map { try choice($0, key: "status", of: StreamEvent.Status.self) }
            let message = arguments.isEmpty ? nil : try singleLine(arguments, key: "message", limit: messageLimit)
            guard message != nil || status != nil else { throw MCPError.invalidParams("Set message, status or both.") }
            let event = try await perform(.updateTask(id, message: message, status: status))
            return .text("\(event.status?.rawValue ?? "updated")  \(event.message)")
        }
        return server
    }

    private static let messageLimit = 160
    private static let messageProperty: Value = ["type": "string", "minLength": 1, "maxLength": .int(messageLimit)]
    private static let messageSchema: Value = [
        "type": "object",
        "properties": ["message": messageProperty, "type": ["type": "string", "enum": choices(StreamEvent.Work.self)]],
        "required": ["message"],
        "additionalProperties": false
    ]

    private static func message(_ arguments: [String: Value]) throws -> (String, StreamEvent.Work?) {
        var arguments = arguments
        let work = try arguments.removeValue(forKey: "type").map { try choice($0, key: "type", of: StreamEvent.Work.self) }
        return (try singleLine(arguments, key: "message", limit: messageLimit), work)
    }

    private static func choices<Choice: CaseIterable & RawRepresentable<String>>(_ type: Choice.Type) -> Value {
        .array(type.allCases.map { .string($0.rawValue) })
    }

    private static func choice<Choice: CaseIterable & RawRepresentable<String>>(_ value: Value, key: String, of type: Choice.Type) throws -> Choice {
        guard let choice = value.stringValue.flatMap(Choice.init) else {
            let names = type.allCases.map(\.rawValue).formatted(.list(type: .or))
            throw MCPError.invalidParams("Set \(key) to \(names), or leave it out.")
        }
        return choice
    }

    private static func singleLine(_ arguments: [String: Value], key: String, limit: Int) throws -> String {
        guard arguments.count == 1,
              let value = arguments[key]?.stringValue,
              value.unicodeScalars.count <= limit,
              value.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil,
              !value.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw MCPError.invalidParams("Provide only \(key), one nonblank line of up to \(limit) characters.")
        }
        return value.trimmingCharacters(in: .whitespaces)
    }
}
