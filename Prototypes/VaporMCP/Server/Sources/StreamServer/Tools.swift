import Foundation
import MCP

extension Server {
    static func widget(report: @escaping Reporter) async -> Server {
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
                    Never include prompts, transcripts, commands, code, personal details or secrets.
                    """,
                inputSchema: [
                    "type": "object",
                    "properties": ["message": ["type": "string", "minLength": 1, "maxLength": 160]],
                    "required": ["message"],
                    "additionalProperties": false
                ]
            )
        ) { arguments, _ in
            let message = try singleLine(arguments, key: "message", limit: 160)
            let milestone = Milestone(message: message)
            await report(.milestone(milestone))
            return .text("\(milestone.timestamp.ISO8601Format())  \(message)")
        }
        return server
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
