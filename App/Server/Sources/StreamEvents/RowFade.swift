import Foundation

/// When a pane's rows fade out of the widget.
public struct RowFade: Equatable, Sendable {
    /// How long a row stays, or nothing to keep it.
    public var delay: TimeInterval?
    /// Gives every row its full time again from this moment, such as after a scroll.
    public var restartedAt: Date?

    public init(delay: TimeInterval? = nil, restartedAt: Date? = nil) {
        self.delay = delay
        self.restartedAt = restartedAt
    }

    /// When a row is due to fade, or nothing when it stays. A working task stays until it finishes.
    ///
    /// A row's time counts from `changedAt` when given, and otherwise from when it finished or arrived.
    public func date(for event: StreamEvent, changedAt: Date? = nil) -> Date? {
        guard let delay, event.status != .active else { return nil }
        let shownAt = changedAt ?? event.finishedAt ?? event.timestamp
        return max(shownAt, restartedAt ?? shownAt).addingTimeInterval(delay)
    }
}
