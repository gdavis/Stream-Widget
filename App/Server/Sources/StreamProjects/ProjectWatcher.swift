import Foundation

/// Finds new commits and builds by reading what Git and Xcode write to disk. Everything from before it was created is left out.
public actor ProjectWatcher {
    public static let buildsFolder = URL.libraryDirectory.appending(path: "Developer/Xcode/DerivedData")
    private struct Info: Decodable { let WorkspacePath: String }

    private let projects: [WatchedFolder.Project]
    private let showsCommits: Bool
    private let showsBuilds: Bool
    private let buildsFolder: URL
    private let start = Date.now
    /// How much of each Git log was already read.
    private var read: [URL: UInt64] = [:]
    private var buildProjects: [URL: URL] = [:]
    private var listDates: [URL: Date] = [:]
    private var seenBuilds: Set<String> = []

    public init(folders: [WatchedFolder], showsCommits: Bool, showsBuilds: Bool, buildsFolder: URL = ProjectWatcher.buildsFolder) {
        projects = WatchedFolder.projects(in: folders)
        self.showsCommits = showsCommits
        self.showsBuilds = showsBuilds
        self.buildsFolder = buildsFolder
        guard showsCommits else { return }
        for checkout in projects.map(\.url).flatMap(GitCheckout.all) { read[checkout.log] = Self.size(of: checkout.log) }
    }

    public static func hasRepository(in folder: URL) -> Bool { !GitCheckout.all(in: folder).isEmpty }

    /// The repositories inside a folder, as paths relative to it.
    @concurrent
    public static func repositories(in folder: URL) async throws -> [String] { try GitCheckout.repositories(under: folder) }

    /// What happened since the last check.
    public func check() -> [ProjectActivity] {
        (showsCommits ? projects.flatMap(commits) : []) + (showsBuilds ? builds() : [])
    }

    private func commits(in project: WatchedFolder.Project) -> [ProjectActivity] {
        GitCheckout.all(in: project.url).flatMap { checkout in
            newLines(of: checkout.log).map { GitCheckout.commits(in: $0, endingOn: checkout.branch) } ?? []
        }.map { .commit(folder: project.url, branch: project.showsBranches ? $0 : nil) }
    }

    private func newLines(of log: URL) -> String? {
        let start = read[log] ?? 0
        guard let size = Self.size(of: log), size != start else { return nil }
        guard size > start else {
            // git shortened the log, so what's left is old
            read[log] = size
            return nil
        }
        guard let file = try? FileHandle(forReadingFrom: log) else { return nil }
        defer { try? file.close() }
        guard (try? file.seek(toOffset: start)) != nil, let data = try? file.readToEnd(),
              let end = data.lastIndex(of: UInt8(ascii: "\n")) else { return nil }
        let lines = data[...end]
        read[log] = start + UInt64(lines.count)
        return String(decoding: lines, as: UTF8.self)
    }

    private func builds() -> [ProjectActivity] {
        let watched = projects.map(\.url).flatMap { project in
            ([project] + GitCheckout.all(in: project).map(\.folder)).map { (project: project, components: $0.resolvedComponents) }
        }
        let all = (try? FileManager.default.contentsOfDirectory(at: buildsFolder, includingPropertiesForKeys: nil)) ?? []
        return all.flatMap { folder -> [ProjectActivity] in
            guard let components = buildProject(for: folder)?.resolvedComponents,
                  let owner = watched.filter({ components.starts(with: $0.components) })
                      .max(by: { $0.components.count < $1.components.count }) else { return [] }
            return newBuilds(in: folder, of: owner.project)
        }
    }

    /// The project or workspace that a build folder belongs to.
    private func buildProject(for folder: URL) -> URL? {
        if let known = buildProjects[folder] { return known }
        guard let data = try? Data(contentsOf: folder.appending(path: "info.plist")),
              let info = try? PropertyListDecoder().decode(Info.self, from: data) else { return nil }
        buildProjects[folder] = URL(filePath: info.WorkspacePath)
        return buildProjects[folder]
    }

    private func newBuilds(in folder: URL, of project: URL) -> [ProjectActivity] {
        let file = folder.appending(path: "Logs/Build/LogStoreManifest.plist")
        guard let date = try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date,
              date > start, date != listDates[file], let list = BuildList(file: file) else { return [] }
        listDates[file] = date
        return list.logs.values.compactMap { build -> (Date, ProjectActivity)? in
            guard let id = build.uniqueIdentifier, let finishedAt = build.finishedAt, finishedAt > start,
                  let scheme = build.scheme, let result = build.result, seenBuilds.insert(id).inserted else { return nil }
            return (finishedAt, .build(folder: folder, project: project, scheme: scheme, result: result))
        }.sorted { $0.0 < $1.0 }.map(\.1)
    }

    private static func size(of file: URL) -> UInt64? {
        (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.uint64Value
    }
}
