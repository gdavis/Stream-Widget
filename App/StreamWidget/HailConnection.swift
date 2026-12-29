import AppKit
import Observation
import StreamSpeech

/// Stays connected to Hail, the app that reads messages aloud, for as long as both apps are open.
@MainActor
@Observable
final class HailConnection {
    enum Status {
        case off, notRunning, connecting, waitingForApproval, connected, refused, outdated
    }

    private static let bundleID = "com.incominghail.Hail"
    private static let pause = Duration.seconds(3)
    /// How long to keep asking a running Hail that doesn't answer.
    private static let patience = Duration.seconds(120)
    // NOTE: Hail doesn't say why it turned a request down. It answers at once while it's opening or already showing a request, and
    // stops waiting for the user after 7 seconds, so an answer in between was the user's own.
    private static let refusalTime = Duration.seconds(1)..<Duration.seconds(6.5)

    private(set) var status = Status.off
    /// The voices that messages can use, which Hail takes a while to load after it opens.
    private(set) var voices: [HailVoice] = []
    /// Why Hail didn't take the latest message.
    private(set) var errorMessage: String?
    @ObservationIgnored private var link: HailLink?
    @ObservationIgnored private var task: Task<Void, Never>?

    func start() {
        task?.cancel()
        task = Task { await stayConnected() }
    }

    func stop() {
        task?.cancel()
        task = nil
        status = .off
        errorMessage = nil
    }

    func play(_ message: SpokenMessage, id: UUID, voice: String?, picture: Data?) async {
        guard let link else { return }
        do {
            try await link.play(message, id: id, voice: voice, picture: picture)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func cancel(_ ids: [UUID]) async {
        guard let link, !ids.isEmpty else { return }
        do {
            try await link.cancel(ids)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func stayConnected() async {
        while !Task.isCancelled {
            let running = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).first { !$0.isTerminated }
            guard let hail = running, let executable = hail.executableURL else {
                status = .notRunning
                try? await Task.sleep(for: Self.pause)
                continue
            }
            await stayConnected(to: hail, executable: executable)
        }
    }

    /// Returns when Hail quits, or when this task is cancelled.
    private func stayConnected(to hail: NSRunningApplication, executable: URL) async {
        status = .connecting
        var deadline = ContinuousClock.now + Self.patience
        while !Task.isCancelled, !hail.isTerminated {
            let start = ContinuousClock.now
            let link = try? HailLink(executable: executable)
            do {
                try await link?.open()
                if let link, !Task.isCancelled {
                    await use(link, while: hail)
                    deadline = .now + Self.patience
                }
            } catch HailLink.Problem.outdated {
                await stopTrying(.outdated, until: hail)
            } catch {
                if Self.refusalTime.contains(.now - start) || .now > deadline {
                    await stopTrying(.refused, until: hail)
                } else if !Task.isCancelled {
                    status = .waitingForApproval
                }
            }
            await link?.close()
            try? await Task.sleep(for: Self.pause)
        }
    }

    private func use(_ link: HailLink, while hail: NSRunningApplication) async {
        self.link = link
        status = .connected
        while !Task.isCancelled, !hail.isTerminated, await link.isOpen {
            if voices.isEmpty { voices = (try? await link.voices()) ?? [] }
            try? await Task.sleep(for: Self.pause)
        }
        self.link = nil
        voices = []
        if !Task.isCancelled { status = .connecting }
    }

    private func stopTrying(_ status: Status, until hail: NSRunningApplication) async {
        guard !Task.isCancelled else { return }
        self.status = status
        while !Task.isCancelled, !hail.isTerminated { try? await Task.sleep(for: Self.pause) }
    }
}
