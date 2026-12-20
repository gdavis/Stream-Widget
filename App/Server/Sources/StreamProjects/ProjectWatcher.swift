import Foundation

/// Finds new commits and builds by reading what Git and Xcode write to disk. Everything from before it was created is left out.
public actor ProjectWatcher {
    public static let buildsFolder = URL.libraryDirectory.appending(path: "Developer/Xcode/DerivedData")
    private struct Info: Decodable { let WorkspacePath: String }

    private let folders: [URL]
    private let showsCommits: Bool
    private let showsBuilds: Bool
    private let buildsFolder: URL
    private let start = Date.now
    /// How much of each Git log was already read.
    private var read: [URL: UInt64] = [:]
    private var projects: [URL: URL] = [:]
    private var listDates: [URL: Date] = [:]
    private var seenBuilds: Set<String> = []

    public init(folders: [URL], showsCommits: Bool, showsBuilds: Bool, buildsFolder: URL = ProjectWatcher.buildsFolder) {
        self.folders = folders
        self.showsCommits = showsCommits
        self.showsBuilds = showsBuilds
        self.buildsFolder = buildsFolder
        guard showsCommits else { return }
        for checkout in folders.flatMap(GitCheckout.all) { read[checkout.log] = Self.size(of: checkout.log) }
    }

    public static func hasRepository(in folder: URL) -> Bool { !GitCheckout.all(in: folder).isEmpty }

    /// What happened since the last check.
    public func check() -> [ProjectActivity] {
        (showsCommits ? folders.flatMap(commits) : []) + (showsBuilds ? builds() : [])
    }

    private func commits(in folder: URL) -> [ProjectActivity] {
        GitCheckout.all(in: folder).flatMap { checkout in
            newLines(of: checkout.log).map { GitCheckout.commits(in: $0, endingOn: checkout.branch) } ?? []
        }.map { .commit(folder: folder, branch: $0) }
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
        let watched = folders.flatMap { folder in
            ([folder] + GitCheckout.all(in: folder).map(\.folder)).map { (folder: folder, components: Self.components(of: $0)) }
        }
        let all = (try? FileManager.default.contentsOfDirectory(at: buildsFolder, includingPropertiesForKeys: nil)) ?? []
        return all.flatMap { folder -> [ProjectActivity] in
            guard let components = project(for: folder).map(Self.components),
                  let owner = watched.first(where: { components.starts(with: $0.components) }) else { return [] }
            return newBuilds(in: folder, of: owner.folder)
        }
    }

    /// The project or workspace that a build folder belongs to.
    private func project(for folder: URL) -> URL? {
        if let known = projects[folder] { return known }
        guard let data = try? Data(contentsOf: folder.appending(path: "info.plist")),
              let info = try? PropertyListDecoder().decode(Info.self, from: data) else { return nil }
        projects[folder] = URL(filePath: info.WorkspacePath)
        return projects[folder]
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

    private static func components(of url: URL) -> [String] { url.resolvingSymlinksInPath().standardizedFileURL.pathComponents }
}
