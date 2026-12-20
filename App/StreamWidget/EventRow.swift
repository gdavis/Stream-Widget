import StreamEvents
import SwiftUI

struct EventRow: View {
    let event: StreamEvent

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(event.timestamp, style: .time)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            EventIcon(event: event).frame(width: 18)
            Text(event.message)
                .strikethrough(event.isHidden)
                .foregroundStyle(event.isHidden ? .secondary : .primary)
            Spacer()
            if event.isHidden {
                Text("Removed").font(.caption).foregroundStyle(.secondary)
            }
            TaskStatus(event: event).font(.caption)
            Text("\(Text(event.category.title)) · \(event.origin)").font(.caption).foregroundStyle(.secondary)
        }
    }
}

extension View {
    /// Keeps a list on its newest event until the user scrolls away from the bottom.
    func followsLatest(_ events: [StreamEvent]) -> some View {
        modifier(FollowLatest(latest: events.last?.id))
    }
}

private struct FollowLatest: ViewModifier {
    let latest: StreamEvent.ID?
    @State private var isAtBottom = true

    private struct Position: Equatable {
        let offset: CGFloat
        let height: CGFloat
        let isAtBottom: Bool
    }

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content
                .onScrollGeometryChange(for: Position.self) { geometry in
                    Position(
                        offset: geometry.contentOffset.y,
                        height: geometry.contentSize.height,
                        // lists keep a margin below the last row
                        isAtBottom: geometry.visibleRect.maxY >= geometry.contentSize.height - 20
                    )
                } action: { old, new in
                    // a new row also moves the bottom, so only a scroll counts as leaving it
                    if new.isAtBottom || (old.height == new.height && old.offset != new.offset) { isAtBottom = new.isAtBottom }
                }
                .onChange(of: latest, initial: true) {
                    guard isAtBottom, let latest else { return }
                    Task { proxy.scrollTo(latest, anchor: .bottom) }
                }
        }
    }
}
