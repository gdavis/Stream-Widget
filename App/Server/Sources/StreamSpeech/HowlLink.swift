import Foundation
import MCP
import System

/// A connection to the running Howl, through a helper process that Howl's own executable runs as.
public final class HowlLink: Sendable {
    public enum Problem: Error {
        /// This version of Howl doesn't read viewers' messages.
        case outdated
    }

    private let helper: Process
    // the pipes close when they're released
    private let toHowl = Pipe()
    private let fromHowl = Pipe()
    // asking which versions Howl supports first would show its access request twice
    private let tools = HowlTools(client: Client(
        name: "Stream Widget", version: "1.0", configuration: [.handshake, .connectTimeout(.seconds(15)), .requestTimeout(.seconds(10))]
    ))

    /// Starts the helper. Howl asks the user to approve this app the first time.
    /// - Parameter executable: The executable of the Howl that's running.
    public init(executable: URL) throws {
        helper = Process()
        helper.executableURL = executable
        helper.arguments = ["--mcp-stdio", "--messages", "--agent", "Stream Widget"]
        helper.standardInput = toHowl
        helper.standardOutput = fromHowl
        helper.standardError = FileHandle.nullDevice
        try helper.run()
    }

    public var isOpen: Bool {
        get async { await tools.client.isConnected }
    }

    public func open() async throws {
        let transport = StdioTransport(
            input: FileDescriptor(rawValue: fromHowl.fileHandleForReading.fileDescriptor),
            output: FileDescriptor(rawValue: toHowl.fileHandleForWriting.fileDescriptor)
        )
        _ = try await tools.client.connect(transport: transport)
        guard try await tools.areAvailable() else { throw Problem.outdated }
    }

    public func close() async {
        await tools.client.disconnect()
        helper.terminate()
    }

    public func voices() async throws -> [HowlVoice] { try await tools.voices() }

    /// Has Howl read a message after those that it already has.
    public func play(_ message: SpokenMessage, id: UUID, voice: String?, picture: Data?) async throws {
        try await tools.play(message, id: id, voice: voice, picture: picture)
    }

    /// Drops messages that haven't been heard, and stops one that's being read. Howl takes up to 100 at a time.
    public func cancel(_ ids: some Collection<UUID> & Sendable) async throws { try await tools.cancel(ids) }
}
