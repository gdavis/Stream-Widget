import Foundation

/// Something that happened in a project the streamer chose to watch.
public enum ProjectActivity: Equatable, Sendable {
    /// A new commit. The branch is missing when none is checked out or its name is hidden.
    case commit(folder: URL, branch: String?)
    /// A finished build. Its folder is where Xcode keeps the build, which differs for each copy of a project,
    /// and its project is the watched project that the copy belongs to.
    case build(folder: URL, project: URL, scheme: String, result: BuildResult)
}

public enum BuildResult: Equatable, Sendable {
    case succeeded
    case failed(errors: Int)
}
