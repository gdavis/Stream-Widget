import Foundation
import MCP
import StreamEvents

typealias ActionHandler = @Sendable (AgentAction) async throws -> StreamEvent
typealias AttentionHandler = @Sendable (_ message: String, _ project: String?) async -> Void

extension Server {
    static func widget(perform: @escaping ActionHandler, alert: @escaping AttentionHandler) async -> Server {
        let server = Server(name: "stream-widget", version: "0.3.0", instructions: instructions)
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
                    Publish one short, public development event on the live stream. \
                    Use start_task instead for work you'll finish later. \
                    Set type to the kind of work it's about, and leave it out if none fits. \
                    \(projectRule) \(privacyRule)
                    """,
                inputSchema: messageSchema
            )
        ) { arguments, _ in
            let (message, work, project) = try message(arguments)
            let event = try await perform(.log(message, work, project: project))
            return .text("\(event.timestamp.ISO8601Format())  \(event.message)")
        }
        await server.addTool(
            Tool(
                name: "start_task",
                description: """
                    Show a task you're starting on the live stream, marked as in progress. \
                    \(startRule) \(milestoneRule) \(retryRule) \
                    Returns its id. Call update_task with that id when it's completed or failed. \
                    Set type to the kind of work it's about, and leave it out if none fits. \
                    \(projectRule) \(privacyRule)
                    """,
                inputSchema: messageSchema
            )
        ) { arguments, _ in
            let (message, work, project) = try message(arguments)
            let event = try await perform(.startTask(message, work, project: project))
            return .text("Started task \(event.id.uuidString). Call update_task with this id when it's completed or failed.")
        }
        await server.addTool(
            Tool(
                name: "update_task",
                description: """
                    Update a task you started with start_task. \
                    Set status when it's completed or failed, and message to replace its text, such as with the result. \
                    Put the result here instead of calling log_event. \
                    \(privacyRule)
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
        await server.addTool(
            Tool(
                name: "needs_attention",
                description: """
                    Tell the user with a silent notification on their Mac that you're blocked until they respond, \
                    such as waiting for an answer, a decision or an approval. \
                    Never use it for progress, results or finished work. It isn't shown on stream. \
                    \(projectRule) \(attentionRule)
                    """,
                inputSchema: attentionSchema
            )
        ) { arguments, _ in
            var arguments = arguments
            let project = try arguments.removeValue(forKey: "project").map {
                try singleLine(["project": $0], key: "project", limit: projectLimit)
            }
            await alert(try singleLine(arguments, key: "message", limit: messageLimit), project)
            return .text("Asked for the user's attention.")
        }
        return server
    }

    private static let instructions = """
        Stream Widget shows the user's development progress to viewers of their live stream. \
        Nothing is published unless the streamer has started a session in the app.
        - \(startRule) \(loadRule) Give it one sentence about the task, such as "Fixing the restore button." \(projectRule)
        - \(milestoneRule)
        - When the work is done or abandoned, call update_task with its id, status completed or failed, \
        and the result as the message, such as "Fixed the restore button." Don't log the result again.
        - Change a running task's message only for a significant blocker or how it was resolved.
        - Use log_event for a notable result outside a task. Skip routine steps, file reads, small edits and repeats.
        - Call needs_attention only when you're blocked until the user responds, such as for an answer, a decision \
        or an approval. It sends a private notification that isn't shown on stream. \(attentionRule)
        - \(privacyRule) If no safe summary exists, publish nothing.
        - \(retryRule) If the server can't be reached, stop using it. \
        Never retry a failed call, and don't tell the user about reporting failures unless they ask.
        - Reporting never delays or changes the user's work.
        """

    static let startRule = """
        When the user's message starts a new task, not a question or a follow-up to the task in progress, \
        call start_task in your first batch of tool calls, before research or planning.
        """

    static let loadRule = "If your tools load on demand, load start_task and update_task first."

    private static let milestoneRule = """
        A task is a milestone: a new commit-sized piece of work, such as a feature, a design or a bug fix, \
        that isn't a direct continuation of the task in progress. Research and planning for it belong to that task, \
        and follow-up corrections, review changes and later steps of the same plan stay in it.
        """

    private static let privacyRule = """
        Write one original sentence for viewers, at most \(messageLimit) characters. Never include secrets, credentials, \
        personal details, file paths, code, commands, tool output, conversation text or your reasoning.
        """

    private static let attentionRule = """
        Write one generic sentence of at most \(messageLimit) characters, since it appears on the user's main display. \
        Never include secrets, credentials, personal details, file paths, code, commands or tool output.
        """

    private static let projectRule = """
        Set project to the name of the repository's main folder, such as "Stream-Widget", even in a worktree, \
        so viewers can tell projects apart.
        """

    private static let retryRule = """
        If a call says no session is running, publish nothing more for that work and don't mention it. \
        Try again only when you begin your next task.
        """

    private static let messageLimit = 160
    private static let projectLimit = 60
    private static let messageProperty: Value = ["type": "string", "minLength": 1, "maxLength": .int(messageLimit)]
    private static let projectProperty: Value = ["type": "string", "minLength": 1, "maxLength": .int(projectLimit)]
    private static let messageSchema: Value = [
        "type": "object",
        "properties": [
            "message": messageProperty,
            "type": ["type": "string", "enum": choices(StreamEvent.Work.self)],
            "project": projectProperty
        ],
        "required": ["message"],
        "additionalProperties": false
    ]
    private static let attentionSchema: Value = [
        "type": "object",
        "properties": ["message": messageProperty, "project": projectProperty],
        "required": ["message"],
        "additionalProperties": false
    ]

    private static func message(_ arguments: [String: Value]) throws -> (String, StreamEvent.Work?, String?) {
        var arguments = arguments
        let work = try arguments.removeValue(forKey: "type").map { try choice($0, key: "type", of: StreamEvent.Work.self) }
        let project = try arguments.removeValue(forKey: "project").map {
            try singleLine(["project": $0], key: "project", limit: projectLimit)
        }
        return (try singleLine(arguments, key: "message", limit: messageLimit), work, project)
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
