import StreamEvents
import SwiftUI

/// The message the streamer picked out, which fills the widget until it's closed.
@MainActor
@Observable
final class Spotlight {
    private static let duration: TimeInterval = 0.4
    private static let animation = Animation.easeInOut(duration: duration)
    /// Stays set while the message shrinks back into its row.
    private(set) var entry: StreamEvent?
    /// Where the message's row is in the widget, or nothing when it's out of view.
    private(set) var row: CGRect?
    private(set) var isOpen = false
    @ObservationIgnored private weak var feed: FeedController?
    @ObservationIgnored private var closing: Task<Void, Never>?

    /// Swaps the row and the message while they still overlap, at the start of growing and the end of shrinking.
    var fade: Animation {
        let fade = Animation.easeInOut(duration: Self.duration / 2)
        return isOpen ? fade : fade.delay(Self.duration / 2)
    }

    /// Whether an entry's message is taking the place of its row.
    func isShowing(_ id: StreamEvent.ID) -> Bool { isOpen && entry?.id == id }

    func show(_ entry: StreamEvent, in feed: FeedController) {
        guard self.entry == nil else { return }
        self.feed = feed
        row = feed.frame(of: entry.id)
        self.entry = entry
    }

    func open() {
        withAnimation(Self.animation) { isOpen = true }
    }

    func close() {
        guard isOpen, let entry else { return }
        row = feed?.frame(of: entry.id)
        withAnimation(Self.animation) { isOpen = false }
        // NOTE: An animation's completion also waits for the pulse of a working task, which never ends.
        closing = Task {
            try? await Task.sleep(for: .seconds(Self.duration))
            if !Task.isCancelled { self.entry = nil }
        }
    }

    /// Takes the message off at once, for one that was removed.
    func remove() {
        closing?.cancel()
        isOpen = false
        entry = nil
    }
}

struct SpotlightView: View {
    private static let margin: CGFloat = 24
    private static let scales: [CGFloat] = Array(stride(from: 4.5, through: 0.5, by: -0.1))
    let spotlight: Spotlight
    let entry: StreamEvent
    /// Whether the message is still allowed on stream.
    let isVisible: Bool
    @State private var fit: Fit?

    var body: some View {
        GeometryReader { geometry in
            let area = CGRect(origin: .zero, size: geometry.size).insetBy(dx: Self.margin, dy: Self.margin)
            ZStack(alignment: .topLeading) {
                Color.widget.opacity(spotlight.isOpen ? 0.92 : 0)
                ruler(for: area.size)
                if let fit {
                    GrowingMessage(spotlight: spotlight, entry: entry, area: area, fit: fit)
                }
            }
        }
        .contentShape(.rect)
        // the window handles clicks elsewhere, but passes on those over a jump button
        .onTapGesture(perform: spotlight.close)
        .onChange(of: fit != nil) { spotlight.open() }
        .onChange(of: isVisible) { if !isVisible { spotlight.remove() } }
    }

    /// Finds the largest size that fits, without showing it.
    private func ruler(for size: CGSize) -> some View {
        ViewThatFits(in: .vertical) {
            ForEach(scales(for: size.width), id: \.self) { scale in
                WidgetRow(entry: entry)
                    .modifier(WidgetText())
                    .environment(\.widgetScale, scale)
                    .onGeometryChange(for: Fit.self) { Fit(scale: scale, height: $0.size.height) } action: { fit = $0 }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .hidden()
    }

    /// The sizes to try, largest first, leaving out those too large for the longest word or a task's details.
    private func scales(for width: CGFloat) -> [CGFloat] {
        let words = "\(entry.sender) \(entry.message)".split(whereSeparator: \.isWhitespace)
        // links and other very long words can wrap
        let longestWord = CGFloat(min(words.map(\.count).max() ?? 0, 20))
        // the project and a task's time and status share one line with its sender, in smaller text
        let project = entry.project.map { min($0.count, 20) + 1 } ?? 0
        let details = entry.status == nil && entry.project == nil ? 0 : CGFloat(min(entry.sender.count, 20) + project + 23) * 0.8
        // icons take about four letters
        let largest = width / ((max(longestWord, details) + 4) * WidgetText.size * 0.62)
        return Self.scales.filter { $0 <= max(largest, Self.scales.last ?? 0) }
    }
}

/// The size a message has when it fills the widget.
private struct Fit: Equatable {
    let scale: CGFloat
    let height: CGFloat
}

/// A message laid out at its final size, which grows from its row by scaling so its lines never wrap again.
private struct GrowingMessage: View {
    let spotlight: Spotlight
    let entry: StreamEvent
    let area: CGRect
    let fit: Fit
    @Environment(\.widgetScale) private var rowScale

    var body: some View {
        let end = CGPoint(x: area.minX, y: area.midY - fit.height / 2)
        let row = spotlight.isOpen ? nil : spotlight.row
        let origin = row?.origin ?? end
        WidgetRow(entry: entry)
            .modifier(WidgetText())
            .environment(\.widgetScale, fit.scale)
            .frame(width: area.width, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            // starts with its text the same size as in the row, so the two line up as they cross-fade
            .scaleEffect(row == nil ? 1 : rowScale / fit.scale, anchor: .topLeading)
            .offset(x: origin.x, y: origin.y)
            .animation(spotlight.fade) { $0.opacity(spotlight.isOpen ? 1 : 0) }
    }
}
