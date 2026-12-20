import Foundation
import StreamEvents
@testable import StreamProjects
import Testing

final class ProjectWatcherTests {
    private let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private var project: URL { root.appending(path: "Project") }
    private var builds: URL { root.appending(path: "Builds") }

    init() throws {
        for folder in [project, builds] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    private func git(_ arguments: String..., in folder: URL? = nil) throws { try git(arguments, in: folder) }

    private func git(_ arguments: [String], in folder: URL? = nil) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/git")
        process.arguments = ["-c", "user.name=Test", "-c", "user.email=test@example.com"] + arguments
        process.currentDirectoryURL = folder ?? project
        process.environment = ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1", "PATH": "/usr/bin:/bin"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0)
    }

    private func commit(_ options: String..., in folder: URL? = nil) throws {
        try git(["commit", "--allow-empty", "-m", "commit: a private message"] + options, in: folder)
    }

    private func watch(commits: Bool = true, builds showsBuilds: Bool = false) -> ProjectWatcher {
        ProjectWatcher(folders: [project], showsCommits: commits, showsBuilds: showsBuilds, buildsFolder: builds)
    }

    @Test func onlyNewCommitsAreFound() async throws {
        try git("init", "-b", "main")
        try commit()
        let watcher = watch()
        #expect(await watcher.check().isEmpty)
        try commit()
        try commit("--amend")
        #expect(await watcher.check() == [.commit(folder: project, branch: "main")])
        #expect(await watcher.check().isEmpty)
    }

    @Test func eachCommitKeepsTheBranchItWasMadeOn() async throws {
        try git("init", "-b", "main")
        let watcher = watch()
        try commit()
        try git("checkout", "-b", "feature/search")
        try commit()
        try git("checkout", "--detach")
        try commit()
        try git("checkout", "main")
        #expect(await watcher.check() == ["main", "feature/search", nil].map { .commit(folder: project, branch: $0) })
    }

    @Test func worktreesBelongToTheirProject() async throws {
        try git("init", "-b", "main")
        try commit()
        let watcher = watch()
        let worktree = root.appending(path: "Elsewhere")
        try git("worktree", "add", "-b", "fix", worktree.path)
        #expect(await watcher.check().isEmpty)
        try commit(in: worktree)
        #expect(await watcher.check() == [.commit(folder: project, branch: "fix")])

        let alone = ProjectWatcher(folders: [worktree], showsCommits: true, showsBuilds: false, buildsFolder: builds)
        try commit(in: worktree)
        try commit()
        #expect(await alone.check() == [.commit(folder: worktree, branch: "fix")])
    }

    @Test func servicesThatAreOffFindNothing() async throws {
        try git("init", "-b", "main")
        let watcher = watch(commits: false)
        try commit()
        try saveBuilds([("a", "Build App", "E", 1, .now)], for: project)
        #expect(await watcher.check().isEmpty)
        #expect(!ProjectWatcher.hasRepository(in: root))
        #expect(ProjectWatcher.hasRepository(in: project))
    }

    @discardableResult
    private func saveBuilds(_ list: [(id: String, title: String, status: String, errors: Int, end: Date)], for location: URL, name: String = "App-1") throws -> URL {
        let folder = builds.appending(path: name)
        let logs = Dictionary(uniqueKeysWithValues: list.map { build in
            (build.id, [
                "uniqueIdentifier": build.id, "title": build.title, "schemeIdentifier-schemeName": "App",
                "timeStoppedRecording": build.end.timeIntervalSinceReferenceDate,
                "primaryObservable": ["highLevelStatus": build.status, "totalNumberOfErrors": build.errors] as [String: Any]
            ] as [String: Any])
        })
        try FileManager.default.createDirectory(at: folder.appending(path: "Logs/Build"), withIntermediateDirectories: true)
        for (path, contents) in [
            ("info.plist", ["WorkspacePath": location.appending(path: "App.xcodeproj").path]),
            ("Logs/Build/LogStoreManifest.plist", ["logs": logs])
        ] as [(String, [String: Any])] {
            try PropertyListSerialization.data(fromPropertyList: contents, format: .xml, options: 0).write(to: folder.appending(path: path))
        }
        return folder
    }

    @Test func onlyNewBuildsOfWatchedProjectsAreFound() async throws {
        let old = ("old", "Build App", "E", 3, Date.now.addingTimeInterval(-60))
        try saveBuilds([old], for: project)
        let watcher = watch(commits: false, builds: true)
        #expect(await watcher.check().isEmpty)

        let failed = ("failed", "Build App", "E", 2, Date.now.addingTimeInterval(1))
        let warned = ("warned", "Build App", "W", 0, Date.now.addingTimeInterval(2))
        let cleaned = ("cleaned", "Clean App", "S", 0, Date.now.addingTimeInterval(3))
        let folder = try saveBuilds([old, warned, failed, cleaned], for: project)
        try saveBuilds([("other", "Build App", "E", 1, Date.now.addingTimeInterval(1))], for: root.appending(path: "Project 2"), name: "App-2")
        let found = await watcher.check().map { activity in
            guard case .build(let url, let owner, let scheme, let result) = activity else { return "" }
            return "\(url.lastPathComponent) \(owner == project) \(scheme) \(result)"
        }
        #expect(found == ["\(folder.lastPathComponent) true App \(BuildResult.failed(errors: 2))", "App-1 true App \(BuildResult.succeeded)"])
        #expect(await watcher.check().isEmpty)
    }
}

@MainActor
struct ProjectPublisherTests {
    private let events = EventManager()
    private let folder = URL(filePath: "/Project")
    private let builds = URL(filePath: "/DerivedData/App-1")

    private func publisher(window: TimeInterval = 300) -> ProjectPublisher { ProjectPublisher(events: events, commitWindow: window) }
    private var messages: [String] { events.feed.map(\.message) }

    @Test func commitsCloseTogetherShareAnEntryPerBranch() {
        events.startSession()
        let publisher = publisher()
        for branch in ["main", "main", "fix", "main", nil] { publisher.handle(.commit(folder: folder, branch: branch)) }
        #expect(messages == ["3 commits to main", "Committed to fix", "Committed"])
        #expect(events.feed.allSatisfy { $0.source == .git && $0.category == .project && $0.project == "Project" })
    }

    @Test func laterCommitsAndRemovedEntriesStartOver() {
        events.startSession()
        let late = publisher(window: 0)
        late.handle(.commit(folder: folder, branch: "main"))
        late.handle(.commit(folder: folder, branch: "main"))
        #expect(messages == ["Committed to main", "Committed to main"])

        let publisher = publisher()
        publisher.handle(.commit(folder: folder, branch: "main"))
        events.clearFeed()
        publisher.handle(.commit(folder: folder, branch: "main"))
        #expect(messages == ["Committed to main"])
    }

    @Test func onlyFailuresAndTheirFixesAreShown() {
        events.startSession()
        let publisher = publisher()
        func finish(_ result: BuildResult, scheme: String = "App") { publisher.handle(.build(folder: builds, project: folder, scheme: scheme, result: result)) }
        finish(.succeeded)
        #expect(messages.isEmpty)
        finish(.failed(errors: 4))
        finish(.succeeded, scheme: "Other")
        finish(.failed(errors: 1))
        #expect(messages == ["App build failed with 1 error"])
        finish(.succeeded)
        finish(.succeeded)
        finish(.failed(errors: 0))
        #expect(messages == ["App build failed with 1 error", "App build fixed", "App build failed"])
        #expect(events.feed.allSatisfy { $0.project == "Project" })
    }

    @Test func nothingIsShownOutsideARealSession() {
        let publisher = publisher()
        publisher.handle(.commit(folder: folder, branch: "main"))
        events.startSession(isSimulated: true)
        publisher.handle(.build(folder: builds, project: folder, scheme: "App", result: .failed(errors: 1)))
        #expect(events.events.isEmpty)

        events.startSession()
        publisher.handle(.build(folder: builds, project: folder, scheme: "App", result: .failed(errors: 1)))
        events.endSession()
        events.startSession()
        publisher.handle(.build(folder: builds, project: folder, scheme: "App", result: .succeeded))
        #expect(events.events.isEmpty)
    }
}
