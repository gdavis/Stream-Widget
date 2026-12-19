import Foundation

/// A folder with a branch checked out: a repository's own, or one of its worktrees.
struct GitCheckout: Equatable {
    let folder: URL
    private let directory: URL

    /// The log Git adds a line to whenever the checked out commit changes.
    var log: URL { directory.appending(path: "logs/HEAD") }

    /// The current branch, or nothing when a commit is checked out directly.
    var branch: String? {
        let prefix = "ref: refs/heads/"
        guard let head = Self.line(of: directory.appending(path: "HEAD")), head.hasPrefix(prefix) else { return nil }
        return String(head.dropFirst(prefix.count))
    }

    /// The repository in a folder and all its worktrees. A folder that is itself a worktree only includes that one.
    static func all(in folder: URL) -> [GitCheckout] {
        let directory = folder.appending(path: ".git")
        if let link = line(of: directory), link.hasPrefix("gitdir: ") {
            let target = URL(filePath: String(link.dropFirst("gitdir: ".count)), relativeTo: folder.appending(path: "/"))
            return [GitCheckout(folder: folder, directory: target.absoluteURL)]
        }
        guard FileManager.default.fileExists(atPath: directory.appending(path: "HEAD").path) else { return [] }
        let worktrees = try? FileManager.default.contentsOfDirectory(at: directory.appending(path: "worktrees"), includingPropertiesForKeys: nil)
        return [GitCheckout(folder: folder, directory: directory)] + (worktrees ?? []).compactMap { worktree in
            line(of: worktree.appending(path: "gitdir")).map { link in
                let target = URL(filePath: link, relativeTo: worktree.appending(path: "/"))
                return GitCheckout(folder: target.absoluteURL.deletingLastPathComponent(), directory: worktree)
            }
        }
    }

    /// The branch of every new commit in some lines of the log, oldest first. Amended and replayed commits aren't new.
    static func commits(in lines: String, endingOn branch: String?) -> [String?] {
        var branch = branch
        var commits: [String?] = []
        for line in lines.split(separator: "\n").reversed() {
            guard let action = line.split(separator: "\t", maxSplits: 1).dropFirst().first else { continue }
            if ["commit: ", "commit (initial): ", "commit (merge): "].contains(where: action.hasPrefix) {
                commits.append(branch)
            } else if let move = action.wholeMatch(of: /checkout: moving from (\S+) to \S+/) {
                let isCommit = move.output.1.wholeMatch(of: /[0-9a-f]{40}|[0-9a-f]{64}/) != nil
                branch = isCommit ? nil : String(move.output.1)
            }
        }
        return commits.reversed()
    }

    private static func line(of file: URL) -> String? {
        (try? String(contentsOf: file, encoding: .utf8))?.trimmingCharacters(in: .newlines)
    }
}
