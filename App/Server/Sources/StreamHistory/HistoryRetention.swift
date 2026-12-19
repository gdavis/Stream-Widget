import Foundation

public enum HistoryRetention: Int, CaseIterable, Identifiable, Sendable {
    case day = 1
    case week = 7
    case month = 30
    case forever = 0

    public var id: Self { self }

    /// Sessions that ended before this date are no longer kept. `nil` keeps everything.
    public func cutoff(from now: Date = .now) -> Date? {
        guard self != .forever else { return nil }
        return Calendar.current.date(byAdding: .day, value: -rawValue, to: now)
    }
}
