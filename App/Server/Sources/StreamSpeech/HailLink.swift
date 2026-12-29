import Foundation
import MCP
import System

/// A connection to the running Hail, through a helper process that Hail's own executable runs as.
public final class HailLink: Sendable {
    public enum Problem: Error {
        /// This version of Hail doesn't read viewers' messages.
        case outdated
    }

    private let helper: Process
    // the pipes close when they're released
    private let toHail = Pipe()
    private let fromHail = Pipe()
    // asking which versions Hail supports first would show its access request twice
    private let tools = HailTools(client: Client(
        name: "Stream Widget", version: "1.0", configuration: [.handshake, .connectTimeout(.seconds(15)), .requestTimeout(.seconds(10))]
    ))

    /// Starts the helper. Hail asks the user to approve this app the first time.
    /// - Parameter executable: The executable of the Hail that's running.
    public init(executable: URL) throws {
        helper = Process()
        helper.executableURL = executable
        helper.arguments = ["--mcp-stdio", "--messages", "--agent", "Stream Widget"]
        helper.standardInput = toHail
        helper.standardOutput = fromHail
        helper.standardError = FileHandle.nullDevice
        try helper.run()
    }

    public var isOpen: Bool {
        get async { await tools.client.isConnected }
    }

    public func open() async throws {
        let transport = StdioTransport(
            input: FileDescriptor(rawValue: fromHail.fileHandleForReading.fileDescriptor),
            output: FileDescriptor(rawValue: toHail.fileHandleForWriting.fileDescriptor)
        )
        _ = try await tools.client.connect(transport: transport)
        guard try await tools.areAvailable() else { throw Problem.outdated }
    }

    public func close() async {
        await tools.client.disconnect()
        helper.terminate()
    }

    public func voices() async throws -> [HailVoice] { try await tools.voices() }

    /// Has Hail read a message after those that it already has.
    public func play(_ message: SpokenMessage, id: UUID, voice: String?, picture: Data?) async throws {
        try await tools.play(message, id: id, voice: voice, picture: picture)
    }

    /// Drops messages that haven't been heard, and stops one that's being read. Hail takes up to 100 at a time.
    public func cancel(_ ids: some Collection<UUID> & Sendable) async throws { try await tools.cancel(ids) }
}
