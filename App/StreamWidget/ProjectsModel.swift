import Foundation
import Observation
import StreamEvents
import StreamProjects

/// Shows commits and builds from the chosen projects while a session is live.
@MainActor
@Observable
final class ProjectsModel {
    private static let showsCommitsKey = "ProjectsShowCommits"
    private static let showsBuildsKey = "ProjectsShowBuilds"
    private static let foldersKey = "ProjectFolders"
    private static let interval = Duration.seconds(2)
    var showsCommits = UserDefaults.standard.bool(forKey: showsCommitsKey) {
        didSet {
            UserDefaults.standard.set(showsCommits, forKey: Self.showsCommitsKey)
            watch()
        }
    }
    var showsBuilds = UserDefaults.standard.bool(forKey: showsBuildsKey) {
        didSet {
            UserDefaults.standard.set(showsBuilds, forKey: Self.showsBuildsKey)
            watch()
        }
    }
    private(set) var folders = (UserDefaults.standard.stringArray(forKey: foldersKey) ?? []).map { URL(filePath: $0) } {
        didSet {
            UserDefaults.standard.set(folders.map { $0.path(percentEncoded: false) }, forKey: Self.foldersKey)
            watch()
        }
    }
    @ObservationIgnored private let events: EventManager
    @ObservationIgnored private let publisher: ProjectPublisher
    @ObservationIgnored private var task: Task<Void, Never>?

    init(events: EventManager) {
        self.events = events
        publisher = ProjectPublisher(events: events)
    }

    func add(_ new: [URL]) {
        folders += new.filter { !folders.contains($0) }
    }

    func remove(_ folder: URL) {
        folders.removeAll { $0 == folder }
    }

    /// Starts over with the current choices, from this moment on. Without a live session, it only stops.
    func watch() {
        task?.cancel()
        guard events.isLive, showsCommits || showsBuilds, !folders.isEmpty else { return }
        let watcher = ProjectWatcher(folders: folders, showsCommits: showsCommits, showsBuilds: showsBuilds)
        task = Task { [publisher] in
            while (try? await Task.sleep(for: Self.interval)) != nil {
                let found = await watcher.check()
                guard !Task.isCancelled else { return }
                found.forEach(publisher.handle)
            }
        }
    }
}
