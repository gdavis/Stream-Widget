import Foundation

/// One of the builds of Stream Widget on this Mac.
public struct AppCopy: Equatable, Sendable {
    public let executable: String

    public init(executable: String) {
        self.executable = executable
    }

    public var exists: Bool { FileManager.default.isExecutableFile(atPath: executable) }

    /// Fits into a sentence, such as "the Debug build".
    public var name: String {
        if let match = executable.firstMatch(of: /\/Build\/Products\/([^\/]+)\//) { return "the \(match.1) build" }
        let app = executable.firstRange(of: "/Contents/MacOS/").map { String(executable[..<$0.lowerBound]) } ?? executable
        let folder = URL(filePath: app).deletingLastPathComponent()
        let applications = FileManager.default.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask])
        if applications.contains(where: { $0.path == folder.path }) { return "the copy in Applications" }
        return "the copy in \((folder.path as NSString).abbreviatingWithTildeInPath)"
    }
}
