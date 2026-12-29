import Foundation
import MCP

public struct HailVoice: Decodable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    /// Such as the accent.
    public let group: String
}

/// Hail couldn't do what it was asked, in its own words.
public struct HailError: LocalizedError, Equatable {
    public let errorDescription: String?
}

/// The tools that Hail gives an app that sends viewers' messages.
struct HailTools: Sendable {
    private struct VoiceList: Decodable { let voices: [HailVoice] }

    let client: Client

    /// Whether this version of Hail reads viewers' messages. An older one only has its tools for agents.
    func areAvailable() async throws -> Bool {
        try await client.listTools().tools.contains { $0.name == "play_message" }
    }

    func voices() async throws -> [HailVoice] {
        let result = try await call("list_voices", [:])
        return try JSONDecoder().decode(VoiceList.self, from: JSONEncoder().encode(result.structuredContent)).voices
    }

    func play(_ message: SpokenMessage, id: UUID, voice: String?, picture: Data?) async throws {
        var arguments: [String: Value] = ["id": .string(id.uuidString), "title": .string(message.sender), "message": .string(message.text)]
        arguments["subtitle"] = message.reason.map { .string($0) }
        arguments["voice"] = voice.map { .string($0) }
        arguments["picture"] = picture.map { .string($0.base64EncodedString()) }
        try await call("play_message", arguments)
    }

    func cancel(_ ids: some Collection<UUID> & Sendable) async throws {
        try await call("cancel_messages", ["ids": .array(ids.map { .string($0.uuidString) })])
    }

    @discardableResult
    private func call(_ tool: String, _ arguments: [String: Value]) async throws -> CallTool.Result {
        let result = try await client.callTool(name: tool, arguments: arguments)
        guard !result.isError else {
            let explanation = result.content.compactMap { if case .text(let text, _, _) = $0 { text } else { nil } }.joined(separator: " ")
            throw HailError(errorDescription: explanation)
        }
        return result
    }
}
