import StreamEvents
import SwiftUI

struct WidgetFeed: View {
    let widget: WidgetController
    let category: StreamEvent.Category
    let entries: [StreamEvent]
    @Environment(ChatImages.self) private var images
    @State private var isFollowing = true
    @State private var hasNewer = false

    private var held: StreamEvent.ID? {
        widget.spotlight.entry.flatMap { $0.category == category ? $0.id : nil }
    }

    private var showsJump: Bool { !isFollowing || (held != nil && hasNewer) }

    var body: some View {
        FeedList(
            entries: entries,
            spacing: category == .project ? 14 : 8,
            images: images,
            spotlight: widget.spotlight,
            held: held,
            style: FeedStyle(lineLimit: widget.lineLimit(for: category), font: widget.font, scale: widget.textScale),
            fadeDelay: widget.fadeDelay(for: category),
            isFollowing: $isFollowing,
            hasNewer: $hasNewer
        )
            .overlay(alignment: .bottom) {
                if showsJump {
                    JumpButton(widget: widget, category: category) { isFollowing = true }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeOut(duration: 0.18), value: showsJump)
    }
}

private struct JumpButton: View {
    let widget: WidgetController
    let category: StreamEvent.Category
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Jump to Latest", systemImage: "arrow.down")
                .widgetFont(size: 12, weight: .semibold)
                .foregroundStyle(.black)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(.mint, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { widget.buttonFrames[category] = $0 }
        .onDisappear { widget.buttonFrames[category] = nil }
    }
}
