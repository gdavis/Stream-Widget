import Foundation
import MCP
import System

let server = Server(name: "stream-widget", version: "0.1.0")

await server.addTool(
    Tool(
        name: "greet",
        description: "Greet someone by name without publishing an event.",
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
            Publish one brief, public development milestone. Only report a meaningful start, \
            result, blocker or completion. Never send prompts, transcripts, commands, code or secrets.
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
    let entry = "\(Date.now.ISO8601Format())  \(message)"
    let log = try FileDescriptor.open(
        "milestones.log", .writeOnly, options: [.create, .append, .noFollow],
        permissions: [.ownerRead, .ownerWrite]
    )
    try log.closeAfter {
        _ = try log.writeAll((entry + "\n").utf8)
    }
    return .text(entry)
}

func singleLine(_ arguments: [String: Value], key: String, limit: Int) throws -> String {
    guard arguments.count == 1,
          let value = arguments[key]?.stringValue,
          value.unicodeScalars.count <= limit,
          value.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil
    else {
        throw MCPError.invalidParams("Expected only \(key), a single line of up to \(limit) characters.")
    }
    let text = value.trimmingCharacters(in: .whitespaces)
    guard !text.isEmpty else {
        throw MCPError.invalidParams("\(key) cannot be blank.")
    }
    return text
}

do {
    try await server.start(transport: StdioTransport())
    try await server.waitUntilFinished()
} catch {
    FileHandle.standardError.write(Data("StreamWidgetMCP transport failed.\n".utf8))
    exit(1)
}
