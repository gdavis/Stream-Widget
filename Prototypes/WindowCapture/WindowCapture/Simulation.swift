import SwiftUI

@MainActor
@Observable
final class Simulation {
    struct Entry: Identifiable {
        let id: Int
        let time: Date
        let source: Source
        let message: String
    }

    enum Source: String {
        case agent, build, twitch, git

        var icon: String {
            switch self {
            case .agent: "terminal"
            case .build: "hammer.fill"
            case .twitch: "heart.fill"
            case .git: "arrow.triangle.branch"
            }
        }

        var color: Color {
            switch self {
            case .agent: .mint
            case .build: .orange
            case .twitch: .pink
            case .git: .cyan
            }
        }
    }

    private static let samples: [(Source, String)] = [
        (.git, "Checked out feature/session-log"),
        (.agent, "Added a compact layout"),
        (.build, "Compiling the widget…"),
        (.twitch, "pixelpilot followed"),
        (.build, "Build succeeded in 3.2s"),
        (.agent, "Checking message transitions"),
        (.twitch, "devclub raided with 42 viewers"),
        (.agent, "Updated timestamp formatting"),
        (.build, "Running snapshot tests…"),
        (.git, "Saved changes to the log view"),
        (.build, "12 tests passed"),
        (.twitch, "bytewave subscribed for 6 months")
    ]

    var isRunning = true
    private(set) var entries: [Entry] = []
    private(set) var progress = 0.0
    private var sequence = 0

    init() {
        for offset in (-6...0) {
            append(at: .now.addingTimeInterval(Double(offset) * 2))
        }
    }

    func run() async throws {
        while isRunning {
            try await Task.sleep(for: .milliseconds(200))
            withAnimation(.linear(duration: 0.2)) {
                progress += 0.1
            }
            if progress >= 0.99 {
                withAnimation(.easeOut(duration: 0.25)) {
                    append(at: .now)
                }
                progress = 0
            }
        }
    }

    func clear() {
        entries.removeAll()
        progress = 0
    }

    private func append(at time: Date) {
        let sample = Self.samples[sequence % Self.samples.count]
        entries.append(Entry(id: sequence, time: time, source: sample.0, message: sample.1))
        sequence += 1
        if entries.count > 64 {
            entries.removeFirst()
        }
    }
}
