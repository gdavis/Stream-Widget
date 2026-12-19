import StreamEvents
import SwiftUI

struct WidgetView: View {
    let widget: WidgetController
    let events: EventManager

    private var status: (title: LocalizedStringKey, color: Color) {
        if events.isLive { return ("LIVE", .mint) }
        return events.isTesting ? ("TEST", .yellow) : ("OFFLINE", .orange)
    }

    var body: some View {
        let pane = RoundedRectangle(cornerRadius: widget.radius, style: .circular)
        VStack(spacing: 14) {
            HStack(spacing: 9) {
                Image(systemName: "chevron.right.2").foregroundStyle(.mint)
                Text("SESSION LOG").tracking(1.5).bold()
                Spacer()
                Circle()
                    .fill(status.color)
                    .frame(width: 7, height: 7)
                Text(status.title)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
            }
            Rectangle().fill(.white.opacity(0.2)).frame(height: 1)
            if events.feed.isEmpty {
                Text("Waiting for milestones…")
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                MilestoneList(widget: widget, entries: events.feed)
            }
        }
        .font(.system(size: 14, weight: .medium, design: .monospaced))
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .frame(minWidth: 350, minHeight: 180)
        .background(Color(red: 0.045, green: 0.066, blue: 0.105).opacity(widget.opacity), in: pane)
        .clipShape(pane)
    }
}

private struct MilestoneList: View {
    let widget: WidgetController
    let entries: [StreamEvent]
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var isAtBottom = true
    @State private var showsNames = false

    private var isBrowsing: Bool { position.isPositionedByUser && !isAtBottom }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(entries) { entry in
                    MilestoneRow(entry: entry, showsName: showsNames)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .defaultScrollAnchor(.bottom)
        .scrollPosition($position)
        .scrollIndicators(.hidden)
        .onGeometryChange(for: Bool.self) { $0.size.width >= 440 } action: { showsNames = $0 }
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
        .overlay(alignment: .bottom) {
            if isBrowsing {
                JumpButton(widget: widget, action: jumpToLatest)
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
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { widget.buttonFrame = $0 }
        .onDisappear { widget.buttonFrame = nil }
    }
}

private struct MilestoneRow: View {
    let entry: StreamEvent
    let showsName: Bool
    private static let timestamp = Date.VerbatimFormatStyle(
        format: "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)",
        timeZone: .current,
        calendar: .current
    )

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(entry.timestamp, format: Self.timestamp)
                .foregroundStyle(.white.opacity(0.6))
                .fixedSize()
            Image(systemName: entry.style.icon)
                .foregroundStyle(entry.style.color)
                .frame(width: 18)
            if showsName {
                Text(entry.style.name)
                    .foregroundStyle(entry.style.color)
                    .lineLimit(1)
                    .frame(width: 56, alignment: .leading)
            }
            Text(entry.message).fixedSize(horizontal: false, vertical: true)
        }
    }
}
