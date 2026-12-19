import StreamEvents
import SwiftUI

struct WidgetFeed: View {
    let widget: WidgetController
    let category: StreamEvent.Category
    let entries: [StreamEvent]
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var isAtBottom = true

    private var isBrowsing: Bool { position.isPositionedByUser && !isAtBottom }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: category == .project ? 14 : 8) {
                ForEach(entries) { entry in
                    WidgetRow(entry: entry)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .defaultScrollAnchor(.bottom)
        .scrollPosition($position)
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.visibleRect.maxY >= geometry.contentSize.height - 8
        } action: { _, atBottom in
            isAtBottom = atBottom
            if atBottom { position.scrollTo(edge: .bottom) }
        }
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            max(0, geometry.contentSize.height - geometry.containerSize.height)
        } action: { _, bottom in
            if !isBrowsing { position.scrollTo(y: bottom) }
        }
        .animation(.easeOut(duration: 0.22), value: entries.last?.id)
        .task(id: entries.last?.id) {
            // a burst of messages can leave the scroll short of the bottom once its animation ends
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled, !isBrowsing, !isAtBottom { position.scrollTo(edge: .bottom) }
        }
        .overlay(alignment: .bottom) {
            if isBrowsing {
                JumpButton(widget: widget, category: category, action: jumpToLatest)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.18), value: isBrowsing)
    }

    private func jumpToLatest() {
        withAnimation(.easeOut(duration: 0.22)) {
            position.scrollTo(edge: .bottom)
        }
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
