import Foundation
import Observation
import StreamEvents

/// Takes turns showing the streamer's promos at the top of the widget while a session is live.
@MainActor
@Observable
final class PromosModel {
    private static let messagesKey = "PromoMessages"
    private static let intervalKey = "PromoInterval"
    private static let lineDurationKey = "PromoLineDuration"
    /// How many minutes to wait between promos, or zero to never show them by themselves.
    var interval = UserDefaults.standard.object(forKey: intervalKey) as? Int ?? 5 {
        didSet {
            UserDefaults.standard.set(interval, forKey: Self.intervalKey)
            // a promo that's playing picks up the new interval when it ends
            if playing == nil { restart() }
        }
    }
    /// How many seconds each line stays readable.
    var lineDuration = UserDefaults.standard.object(forKey: lineDurationKey) as? Int ?? 4 {
        didSet { UserDefaults.standard.set(lineDuration, forKey: Self.lineDurationKey) }
    }
    private(set) var messages = savedMessages() {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(messages), forKey: Self.messagesKey)
            if let playing, !messages.contains(playing) { restart() }
        }
    }
    /// The line to show in place of the top supporter.
    private(set) var currentLine: PromoLine?
    @ObservationIgnored private let events: EventManager
    @ObservationIgnored private var playing: PromoMessage?
    @ObservationIgnored private var lastPlayed: PromoMessage.ID?
    @ObservationIgnored private var task: Task<Void, Never>?

    init(events: EventManager) {
        self.events = events
    }

    /// Adds a promo, or replaces the one with the same ID.
    func save(_ message: PromoMessage) {
        if let index = messages.firstIndex(where: { $0.id == message.id }) {
            messages[index] = message
        } else {
            messages.append(message)
        }
    }

    func remove(_ id: PromoMessage.ID) {
        messages.removeAll { $0.id == id }
    }

    /// Takes down any promo and waits the full interval again, after playing the given one. Without a live session, nothing follows it.
    func restart(playing first: PromoMessage? = nil) {
        task?.cancel()
        playing = nil
        currentLine = nil
        task = Task {
            if let first { await play(first) }
            while !Task.isCancelled, events.isLive, interval > 0,
                  (try? await Task.sleep(for: .seconds(interval * 60))) != nil {
                if let message = messages.next(after: lastPlayed) { await play(message) }
            }
        }
    }

    private func play(_ message: PromoMessage) async {
        guard !Task.isCancelled else { return }
        playing = message
        lastPlayed = message.id
        for line in message.lines {
            currentLine = line
            try? await Task.sleep(for: .seconds(lineDuration) + HeaderCapsule.changeDuration)
            guard !Task.isCancelled else { return }
        }
        playing = nil
        currentLine = nil
    }

    private static func savedMessages() -> [PromoMessage] {
        UserDefaults.standard.data(forKey: messagesKey)
            .flatMap { try? JSONDecoder().decode([PromoMessage].self, from: $0) } ?? []
    }
}
