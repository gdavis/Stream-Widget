import Foundation

public enum ConfigError: LocalizedError, Equatable {
    case unreadable(String)
    case unsupportedLayout(String)
    case changed(String)

    public var errorDescription: String? {
        switch self {
        case .unreadable(let file): "\(file) isn’t valid, so Stream Widget left it alone. Fix it and try again."
        case .unsupportedLayout(let file): "Stream Widget can’t safely edit \(file) the way it’s written. Set it up yourself instead."
        case .changed(let file): "\(file) changed while Stream Widget was editing it. Try again."
        }
    }
}

/// A file that connecting an agent adds or edits.
protocol SetupFile: Sendable {
    /// Returns nothing if there's nothing to change.
    func change(for action: AgentConfiguration.Action) throws -> ConfigChange?
    /// The copy of the app that the file tells the agent to run, if it names one.
    func executable() throws -> String?
}

/// An edit to one file, for previewing and then making.
public struct ConfigChange: Identifiable, Equatable, Sendable {
    public struct Line: Identifiable, Equatable, Sendable {
        public let id: Int
        public let text: String
        public let isAdded: Bool
    }

    public let url: URL
    /// Nothing if the file doesn't exist yet.
    let before: String?
    /// Nothing if the file goes.
    let after: String?
    /// The folder that goes with the file, if it's only for Stream Widget.
    var folder: URL?

    public var id: URL { url }

    /// The lines that differ, in order.
    public var lines: [Line] {
        let old = before?.components(separatedBy: "\n") ?? []
        let new = after?.components(separatedBy: "\n") ?? []
        let difference = new.difference(from: old)
        var removed = Set<Int>(), added = Set<Int>()
        for case .remove(let offset, _, _) in difference.removals { removed.insert(offset) }
        for case .insert(let offset, _, _) in difference.insertions { added.insert(offset) }
        var lines: [(text: String, isAdded: Bool)] = []
        var oldIndex = 0, newIndex = 0
        while oldIndex < old.count || newIndex < new.count {
            if removed.contains(oldIndex) {
                lines.append((old[oldIndex], false))
                oldIndex += 1
            } else if added.contains(newIndex) {
                lines.append((new[newIndex], true))
                newIndex += 1
            } else {
                oldIndex += 1
                newIndex += 1
            }
        }
        return lines.enumerated().map { Line(id: $0.offset, text: $0.element.text, isAdded: $0.element.isAdded) }
    }

    static func read(_ url: URL) throws -> String? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        guard let text = String(data: try Data(contentsOf: url), encoding: .utf8) else {
            throw ConfigError.unreadable(url.lastPathComponent)
        }
        return text
    }

    func write() throws {
        guard let after else {
            let item = folder ?? url
            if FileManager.default.fileExists(atPath: item.path) { try FileManager.default.removeItem(at: item) }
            return
        }
        // an atomic write would replace a link to a shared settings file with a copy
        let target = url.resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(after.utf8).write(to: target, options: .atomic)
        if before == nil {
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
        }
    }
}
