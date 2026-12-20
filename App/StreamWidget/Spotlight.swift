import StreamEvents
import SwiftUI

/// The message the streamer picked out, which fills the widget until it's closed.
@MainActor
@Observable
final class Spotlight {
    private static let animation = Animation.easeInOut(duration: 0.4)
    /// Stays set while the message shrinks back into its row.
    private(set) var entry: StreamEvent?
    /// Where the message's row is in the widget, or nothing when it's out of view.
    private(set) var row: CGRect?
    private(set) var isOpen = false
    @ObservationIgnored private weak var feed: FeedController?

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
        withAnimation(Self.animation) {
            isOpen = false
        } completion: {
            if !self.isOpen { self.entry = nil }
        }
    }

    /// Takes the message off at once, for one that was removed.
    func remove() {
        isOpen = false
        entry = nil
    }
}

struct SpotlightView: View {
    private static let margin: CGFloat = 24
    private static let scales: [CGFloat] = Array(stride(from: 4.5, through: 0.5, by: -0.1))
    let spotlight: Spotlight
    let entry: StreamEvent
    /// How many lines the message has in its row at most.
    let lineLimit: Int?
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
                    GrowingMessage(
                        entry: entry,
                        lineLimit: lineLimit,
                        row: spotlight.row,
                        area: area,
                        fit: fit,
                        progress: spotlight.isOpen ? 1 : 0
                    )
                        .opacity(spotlight.isOpen || spotlight.row != nil ? 1 : 0)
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

/// A message on its way between its row and the whole widget. Its text wraps again at every step.
private struct GrowingMessage: View, Animatable {
    let entry: StreamEvent
    let lineLimit: Int?
    let row: CGRect?
    let area: CGRect
    let fit: Fit
    nonisolated var progress: CGFloat

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let end = CGRect(x: area.minX, y: area.midY - fit.height / 2, width: area.width, height: fit.height)
        let start = row ?? end
        // a message that's cut off in its row shows more lines as it grows
        let lines = progress < 1 ? lineLimit.map { $0 + Int(progress * 40) } : nil
        WidgetRow(entry: entry)
            .lineLimit(lines)
            .modifier(WidgetText())
            .environment(\.widgetScale, step(from: row == nil ? fit.scale : 1, to: fit.scale))
            .frame(width: step(from: start.width, to: end.width), alignment: .leading)
            .fixedSize()
            .offset(x: step(from: start.minX, to: end.minX), y: step(from: start.minY, to: end.minY))
    }

    private func step(from start: CGFloat, to end: CGFloat) -> CGFloat {
        start + (end - start) * progress
    }
}
