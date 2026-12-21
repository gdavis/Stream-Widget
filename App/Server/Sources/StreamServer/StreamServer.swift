import Configuration
import Foundation
import HTTPTypes
import MCP
import StreamEvents
import Vapor

public enum ServerEvent: Sendable {
    case listening
    case sessions([String])
    /// Tasks whose agent disconnected before finishing them.
    case abandoned(Set<StreamEvent.ID>)
}

/// Something an agent asks to show on stream.
public enum AgentAction: Sendable {
    case log(String, StreamEvent.Work?, project: String?)
    case startTask(String, StreamEvent.Work?, project: String?)
    case updateTask(UUID, message: String?, status: StreamEvent.Status?)
}

public typealias Reporter = @MainActor @Sendable (ServerEvent) -> Void
public typealias Publisher = @MainActor @Sendable (_ action: AgentAction, _ client: ClientIdentity) throws -> StreamEvent
public typealias Alerter = @MainActor @Sendable (_ message: String, _ project: String?, _ client: ClientIdentity) -> Void

public enum StreamServer {
    public static let port = 8787
    public static let endpoint = "http://127.0.0.1:\(port)/mcp"

    @concurrent
    public static func run(access: ClientAccess, publish: @escaping Publisher, alert: @escaping Alerter, report: @escaping Reporter) async throws {
        let app = try Application(.production, configReader: .init(provider: InMemoryProvider(values: [:])))
        app.serverConfiguration.address = .hostname("127.0.0.1", port: port)
        let router = await ClientRouter(access: access, publish: publish, alert: alert, report: report)
        app.all("mcp") { request -> Vapor.Response in
            guard let grant = await access.resolve(request.headers[.authorization]) else {
                return Vapor.Response(status: .unauthorized, headers: [.wwwAuthenticate: "Bearer"])
            }
            if let origin = request.headers[.origin],
               origin != "http://127.0.0.1:\(port)", origin != "http://localhost:\(port)" {
                return Vapor.Response(status: .forbidden)
            }
            guard request.method == .post || request.method == .delete else {
                return Vapor.Response(status: .methodNotAllowed, headers: [.allow: "POST, DELETE"])
            }
            let body = try await request.body.collect(max: 65536)
            let input = MCP.HTTPRequest(
                method: request.method.rawValue,
                headerFields: request.headers.map { ($0.name.rawName, $0.value) },
                body: body,
                path: "/mcp"
            )
            let result = try await router.handle(input, grant: grant)
            return Vapor.Response(mcp: result)
        }

        do {
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask { try await app.run() }
                group.addTask { try await router.expireIdleSessions() }
                _ = try await app.server.listeningAddress
                await report(.listening)
                try await group.next()
                group.cancelAll()
            }
        } catch ServerError.addressInUse {
            await router.shutdown()
            throw StartupError.portBusy
        } catch {
            await router.shutdown()
            throw error
        }
        await router.shutdown()
    }

    private enum StartupError: Error, CustomStringConvertible {
        case portBusy

        var description: String { "Port \(port) is in use. Stop the other server and try again." }
    }
}

private extension Vapor.Response {
    init(mcp response: MCP.HTTPResponse) {
        var headers = HTTPFields()
        for (name, value) in response.headers {
            if let field = HTTPField.Name(name) {
                headers[field] = value
            }
        }
        let body: Body
        switch response.body {
        case .empty:
            body = .empty
        case .data(let data):
            body = .init(data: data)
        case .stream(let events):
            body = .init(stream: { writer in
                for try await chunk in events {
                    try await writer.write(chunk)
                }
            })
        }
        self.init(status: .init(code: response.statusCode), headers: headers, body: body)
    }
}
