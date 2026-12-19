import StreamEvents
import SwiftUI

struct WidgetFeed: View {
    let widget: WidgetController
    let category: StreamEvent.Category
    let entries: [StreamEvent]
    @Environment(ChatImages.self) private var images
    @State private var isFollowing = true

    var body: some View {
        FeedList(entries: entries, spacing: category == .project ? 14 : 8, images: images, isFollowing: $isFollowing)
            .overlay(alignment: .bottom) {
                if !isFollowing {
                    JumpButton(widget: widget, category: category) { isFollowing = true }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeOut(duration: 0.18), value: isFollowing)
    }
}

private struct JumpButton: View {
    let widget: WidgetController
    let category: StreamEvent.Category
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Jump to Latest", systemImage: "arrow.down")
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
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
