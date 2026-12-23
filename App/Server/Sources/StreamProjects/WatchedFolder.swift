import Foundation

/// A folder the streamer chose: one project, or a folder holding several repositories.
public struct WatchedFolder: Equatable, Sendable {
    /// What a scan found in a folder of repositories. It only changes when the folder is scanned again.
    public struct Repositories: Equatable, Codable, Sendable {
        /// Relative to the watched folder.
        public var paths: [String]
        public var switchedOff: Set<String>
        public var showsBranches: Bool

        public init(paths: [String], switchedOff: Set<String> = [], showsBranches: Bool = false) {
            self.paths = paths
            self.switchedOff = switchedOff
            self.showsBranches = showsBranches
        }
    }

    struct Project: Equatable {
        let url: URL
        let showsBranches: Bool
    }

    public let url: URL
    /// Missing when the folder is watched as one project.
    public var repositories: Repositories?

    public init(url: URL, repositories: Repositories? = nil) {
        self.url = url
        self.repositories = repositories
    }

    private var projects: [Project] {
        guard let repositories else { return [Project(url: url, showsBranches: true)] }
        return repositories.paths
            .filter { !repositories.switchedOff.contains($0) }
            .map { Project(url: url.appending(path: $0), showsBranches: repositories.showsBranches) }
    }

    /// Every project to watch, once each. One that was added on its own wins over the same one found by a scan.
    static func projects(in folders: [WatchedFolder]) -> [Project] {
        let ordered = folders.filter { $0.repositories == nil } + folders.filter { $0.repositories != nil }
        var seen: Set<[String]> = []
        return ordered.flatMap(\.projects).filter { seen.insert($0.url.resolvedComponents).inserted }
    }
}

public enum ScanError: LocalizedError, Equatable {
    case tooBroad
    case tooLarge

    public var errorDescription: String? {
        switch self {
        case .tooBroad: "Your home folder and the folders above it can’t be scanned. Choose a folder inside it."
        case .tooLarge: "That folder holds too much to watch. Choose a narrower one."
        }
    }
}

extension URL {
    var resolvedComponents: [String] { resolvingSymlinksInPath().standardizedFileURL.pathComponents }
}
