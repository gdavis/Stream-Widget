import Foundation
import MCP
import StreamEvents

typealias MessagePublisher = @MainActor @Sendable (String, StreamEvent.Work?) throws -> StreamEvent

extension Server {
    static func widget(publish: @escaping MessagePublisher) async -> Server {
        let server = Server(name: "stream-widget", version: "0.2.0")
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
                    Set type to the kind of work it's about, and leave it out if none fits. \
                    Never include prompts, transcripts, commands, code, personal details or secrets.
                    """,
                inputSchema: [
                    "type": "object",
                    "properties": [
                        "message": ["type": "string", "minLength": 1, "maxLength": 160],
                        "type": ["type": "string", "enum": .array(StreamEvent.Work.allCases.map { .string($0.rawValue) })]
                    ],
                    "required": ["message"],
                    "additionalProperties": false
                ]
            )
        ) { arguments, _ in
            var arguments = arguments
            let work = try arguments.removeValue(forKey: "type").map(work)
            let message = try singleLine(arguments, key: "message", limit: 160)
            let event = try await publish(message, work)
            return .text("\(event.timestamp.ISO8601Format())  \(event.message)")
        }
        return server
    }

    private static func work(_ value: Value) throws -> StreamEvent.Work {
        guard let work = value.stringValue.flatMap(StreamEvent.Work.init) else {
            let types = StreamEvent.Work.allCases.map(\.rawValue).formatted(.list(type: .or))
            throw MCPError.invalidParams("Set type to \(types), or leave it out.")
        }
        return work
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
