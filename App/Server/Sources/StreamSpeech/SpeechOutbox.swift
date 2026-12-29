import Foundation

/// Holds each message for a moment before it goes to Hail, so that one that's removed in the meantime is never heard.
@MainActor
public final class SpeechOutbox {
    private enum Stage {
        case waiting, sending, sent, withdrawn
    }

    /// More than Hail keeps waiting, and as many as it cancels at once.
    private static let sentLimit = 100

    private let delay: Duration
    private let cancel: @MainActor ([UUID]) async -> Void
    private var stages: [UUID: Stage] = [:]
    private var sent: [UUID] = []

    /// - Parameter cancel: Stops messages that were already sent.
    public init(delay: Duration, cancel: @escaping @MainActor ([UUID]) async -> Void) {
        self.delay = delay
        self.cancel = cancel
    }

    /// - Parameter send: Called after the delay, unless the message was withdrawn. Returns once Hail has the message.
    public func add(_ id: UUID, send: @escaping @MainActor () async -> Void) {
        stages[id] = .waiting
        Task {
            try? await Task.sleep(for: delay)
            guard stages[id] == .waiting else {
                stages[id] = nil
                return
            }
            stages[id] = .sending
            await send()
            // canceling any sooner could reach Hail before the message does
            if stages[id] == .withdrawn {
                stages[id] = nil
                await cancel([id])
                return
            }
            stages[id] = .sent
            sent.append(id)
            if sent.count > Self.sentLimit { stages[sent.removeFirst()] = nil }
        }
    }

    /// Keeps messages from being heard, even if Hail has started reading them.
    public func withdraw(_ ids: some Sequence<UUID>) async {
        var sent: [UUID] = []
        for id in ids {
            switch stages[id] {
            case .waiting, .sending: stages[id] = .withdrawn
            case .sent: sent.append(id)
            case .withdrawn, nil: break
            }
        }
        if !sent.isEmpty { await cancel(sent) }
    }

    public func withdrawAll() async {
        await withdraw(Array(stages.keys))
    }
}
