import Foundation
import StreamEvents

/// Adds commits and builds to the live session, leaving out everything viewers don't need.
@MainActor
public final class ProjectPublisher {
    private struct Branch: Hashable {
        let folder: URL
        let name: String?
    }

    private struct CommitGroup {
        let event: StreamEvent
        var count = 1
    }

    private struct Build: Hashable {
        let folder: URL
        let project: URL
        let scheme: String
    }

    private let events: EventManager
    private let commitWindow: TimeInterval
    private var sessionID: StreamSession.ID?
    private var commits: [Branch: CommitGroup] = [:]
    /// The entry of each build that's currently failing.
    private var failures: [Build: StreamEvent.ID] = [:]

    /// - Parameter commitWindow: How many seconds after a commit that others on its branch join its entry instead of adding their own.
    public init(events: EventManager, commitWindow: TimeInterval = 300) {
        self.events = events
        self.commitWindow = commitWindow
    }

    public func handle(_ activity: ProjectActivity) {
        guard events.isLive else { return }
        if events.session?.id != sessionID {
            sessionID = events.session?.id
            commits = [:]
            failures = [:]
        }
        switch activity {
        case .commit(let folder, let name): addCommit(to: Branch(folder: folder, name: name))
        case .build(let folder, let project, let scheme, let result): finish(Build(folder: folder, project: project, scheme: scheme), result)
        }
    }

    private func addCommit(to branch: Branch) {
        let target = branch.name.map { " to \($0)" } ?? ""
        if var group = commits[branch], Date.now.timeIntervalSince(group.event.timestamp) < commitWindow,
           events.events.last(where: { $0.id == group.event.id })?.isHidden == false {
            group.count += 1
            commits[branch] = group
            _ = try? events.update(group.event.id, message: "\(group.count) commits\(target)")
        } else if let event = try? events.add("Committed\(target)", source: .git, project: branch.folder.lastPathComponent) {
            commits[branch] = CommitGroup(event: event)
        }
    }

    /// Shows a failure once, however often the build is tried, and then when it's fixed.
    private func finish(_ build: Build, _ result: BuildResult) {
        switch result {
        case .succeeded:
            guard failures.removeValue(forKey: build) != nil else { return }
            _ = try? events.add("\(build.scheme) build fixed", source: .build, project: build.project.lastPathComponent)
        case .failed(let errors):
            let details = errors == 0 ? "" : " with \(errors) \(errors == 1 ? "error" : "errors")"
            let message = "\(build.scheme) build failed\(details)"
            if let id = failures[build] {
                _ = try? events.update(id, message: message)
            } else {
                failures[build] = try? events.add(message, source: .build, project: build.project.lastPathComponent).id
            }
        }
    }
}
