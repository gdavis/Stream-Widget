import Foundation
import MCP

actor SessionRouter {
    private struct Session {
        let server: Server
        let transport: StatefulHTTPServerTransport
        let client: String
        var lastActivity = ContinuousClock.now
    }

    private let publish: MessagePublisher
    private let report: Reporter
    private let statelessServer: Server
    private let statelessTransport = StatelessHTTPServerTransport()
    private var sessions: [String: Session] = [:]
    private var pending = 0

    init(publish: @escaping MessagePublisher, report: @escaping Reporter) async throws {
        self.publish = publish
        self.report = report
        statelessServer = await Server.widget(publish: publish)
        try await statelessServer.start(transport: statelessTransport)
    }

    func handle(_ request: HTTPRequest) async throws -> HTTPResponse {
        if request.statelessProtocolVersion != nil {
            return await statelessTransport.handleRequest(request)
        }
        if let id = request.value(forHeader: HTTPHeaderName.sessionID) {
            guard let session = sessions[id] else {
                return .error(statusCode: 404, .invalidRequest("Unknown session"))
            }
            sessions[id]?.lastActivity = .now
            let response = await session.transport.handleRequest(request)
            if request.method == "DELETE", response.statusCode == 200 {
                await close(id)
            }
            return response
        }

        guard request.method == "POST",
              let data = request.body,
              let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              payload["method"] as? String == "initialize" else {
            return .error(statusCode: 400, .invalidRequest("Initialize a session first."))
        }
        guard sessions.count + pending < 32 else {
            return .error(statusCode: 503, .internalError("Session capacity reached"))
        }

        pending += 1
        defer { pending -= 1 }
        let transport = StatefulHTTPServerTransport()
        let server = await Server.widget(publish: publish)
        try await server.start(transport: transport)
        let response = await transport.handleRequest(request)
        guard let id = response.headers[HTTPHeaderName.sessionID], case .stream = response.body else {
            await server.stop()
            return response
        }
        let params = payload["params"] as? [String: Any]
        let info = params?["clientInfo"] as? [String: Any]
        let client = (info?["name"] as? String) ?? "MCP client"
        sessions[id] = Session(server: server, transport: transport, client: String(client.prefix(48)))
        await report(.sessions(sessions.values.map(\.client).sorted()))
        return response
    }

    private func close(_ id: String) async {
        guard let session = sessions.removeValue(forKey: id) else { return }
        await report(.sessions(sessions.values.map(\.client).sorted()))
        await session.server.stop()
    }

    func expireIdleSessions() async {
        let now = ContinuousClock.now
        for (id, session) in sessions where session.lastActivity.duration(to: now) > .seconds(1800) {
            await close(id)
        }
    }

    func shutdown() async {
        await statelessServer.stop()
        for id in Array(sessions.keys) {
            await close(id)
        }
    }
}
