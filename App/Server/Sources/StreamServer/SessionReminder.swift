import Foundation
import MCP
import os

/// A file that exists only while a session is live, holding a reminder that an agent's prompt hook prints
/// with each message, so agents report a new task when it begins.
public struct SessionReminder: Sendable {
    static let text = "A Stream Widget session is live. \(Server.startRule) \(Server.loadRule)"

    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func write() {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try (Self.text + "\n").write(to: url, atomically: true, encoding: .utf8)
        } catch {
            Self.logger.error("Couldn’t write the session reminder: \(error.localizedDescription)")
        }
    }

    public func remove() {
        do {
            try FileManager.default.removeItem(at: url)
        } catch CocoaError.fileNoSuchFile {
        } catch {
            Self.logger.error("Couldn’t remove the session reminder: \(error.localizedDescription)")
        }
    }

    private static let logger = Logger(subsystem: "local.streamwidget.StreamWidget", category: "Reminder")
}
