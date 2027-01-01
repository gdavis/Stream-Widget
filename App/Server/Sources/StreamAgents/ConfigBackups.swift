import Foundation

/// Copies of configuration files from before Stream Widget edited them. Only the user can read them, because they can hold tokens.
public struct ConfigBackups: Sendable {
    private static let limit = 5

    public let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    /// Backs up every file that a set of changes affects, then makes the changes.
    public func apply(_ changes: [ConfigChange], to name: String) throws {
        for change in changes where try ConfigChange.read(change.url) != change.before {
            throw ConfigError.changed(change.url.lastPathComponent)
        }
        try save(changes, name: name)
        for change in changes { try change.write() }
        try prune(name: name)
    }

    private func save(_ changes: [ConfigChange], name: String) throws {
        let existing = changes.filter { $0.before != nil }
        guard !existing.isEmpty else { return }
        let date = Date.now.formatted(Self.dateFormat)
        let backup = folder.appending(path: "\(date) \(name)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: backup, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        for change in existing {
            // Finder hides names that start with a dot
            let copy = backup.appending(path: String(change.url.lastPathComponent.trimmingPrefix(".")))
            guard FileManager.default.createFile(
                atPath: copy.path, contents: Data((change.before ?? "").utf8), attributes: [.posixPermissions: 0o600]
            ) else { throw CocoaError(.fileWriteUnknown) }
        }
    }

    private func prune(name: String) throws {
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        let backups = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasSuffix(" \(name)") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        for backup in backups.dropLast(Self.limit) { try FileManager.default.removeItem(at: backup) }
    }

    private static let dateFormat = Date.ISO8601FormatStyle(timeZone: .current)
        .year().month().day()
        .dateTimeSeparator(.space)
        .time(includingFractionalSeconds: true)
        .timeSeparator(.omitted)
}
