import Foundation
import Observation
import StreamEvents
import StreamProjects

/// Shows commits and builds from the chosen projects while a session is live.
@MainActor
@Observable
final class ProjectsModel {
    /// Repositories found by a scan, waiting for the streamer to approve watching them.
    struct Proposal {
        let title: String
        /// Everything each scanned folder will hold once approved.
        let folders: [(url: URL, paths: [String])]
    }

    private static let showsCommitsKey = "ProjectsShowCommits"
    private static let showsBuildsKey = "ProjectsShowBuilds"
    private static let foldersKey = "ProjectFolders"
    private static let repositoriesKey = "ProjectRepositories"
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
    private(set) var folders = savedFolders() {
        didSet {
            save()
            watch()
        }
    }
    private(set) var proposal: Proposal?
    private(set) var errorMessage: String?
    @ObservationIgnored private let events: EventManager
    @ObservationIgnored private let publisher: ProjectPublisher
    @ObservationIgnored private var task: Task<Void, Never>?

    init(events: EventManager) {
        self.events = events
        publisher = ProjectPublisher(events: events)
    }

    /// Adds repositories and folders without any right away. Folders of repositories wait for approval.
    func add(_ urls: [URL]) async {
        errorMessage = nil
        var found: [(url: URL, paths: [String])] = []
        var newCount = 0
        for url in urls {
            let existing = folders.first { $0.url == url }
            do {
                let paths = ProjectWatcher.hasRepository(in: url) ? [] : try await ProjectWatcher.repositories(in: url)
                if paths.isEmpty {
                    if existing == nil { folders.append(WatchedFolder(url: url)) }
                } else {
                    let added = Set(paths).subtracting(existing?.repositories?.paths ?? []).count
                    if added > 0 { found.append((url, paths)) }
                    newCount += added
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        guard let first = found.first else { return }
        let place = found.count == 1 ? first.url.lastPathComponent : "\(found.count) folders"
        proposal = Proposal(title: "Watch \(Self.repositories(newCount)) in \(place)?", folders: found)
    }

    /// Scans a folder again. Repositories that are gone drop off right away, and new ones wait for approval.
    func refresh(_ url: URL) async {
        errorMessage = nil
        do {
            let paths = try await ProjectWatcher.repositories(in: url)
            guard let known = folders.first(where: { $0.url == url })?.repositories?.paths else { return }
            update(url) { $0.paths.removeAll { !paths.contains($0) } }
            let added = Set(paths).subtracting(known).count
            guard added > 0 else { return }
            proposal = Proposal(title: "Watch \(added) new \(added == 1 ? "repository" : "repositories")?", folders: [(url, paths)])
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func approve(_ proposal: Proposal) {
        for (url, paths) in proposal.folders {
            if let index = folders.firstIndex(where: { $0.url == url }) {
                var repositories = folders[index].repositories ?? WatchedFolder.Repositories(paths: [])
                repositories.paths = paths
                folders[index].repositories = repositories
            } else {
                folders.append(WatchedFolder(url: url, repositories: WatchedFolder.Repositories(paths: paths)))
            }
        }
    }

    func dismissProposal() {
        proposal = nil
    }

    func update(_ url: URL, _ change: (inout WatchedFolder.Repositories) -> Void) {
        guard let index = folders.firstIndex(where: { $0.url == url }), var repositories = folders[index].repositories else { return }
        change(&repositories)
        folders[index].repositories = repositories
    }

    func remove(_ url: URL) {
        folders.removeAll { $0.url == url }
    }

    func report(_ error: Error) {
        errorMessage = error.localizedDescription
    }

    static func repositories(_ count: Int) -> String { "\(count) \(count == 1 ? "repository" : "repositories")" }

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

    private static func savedFolders() -> [WatchedFolder] {
        let scans = UserDefaults.standard.data(forKey: repositoriesKey)
            .flatMap { try? JSONDecoder().decode([String: WatchedFolder.Repositories].self, from: $0) } ?? [:]
        return (UserDefaults.standard.stringArray(forKey: foldersKey) ?? []).map {
            WatchedFolder(url: URL(filePath: $0), repositories: scans[$0])
        }
    }

    private func save() {
        let paths = folders.map { $0.url.path(percentEncoded: false) }
        let scans = Dictionary(uniqueKeysWithValues: zip(paths, folders.map(\.repositories)).compactMap { path, repositories in
            repositories.map { (path, $0) }
        })
        UserDefaults.standard.set(paths, forKey: Self.foldersKey)
        UserDefaults.standard.set(try? JSONEncoder().encode(scans), forKey: Self.repositoriesKey)
    }
}
