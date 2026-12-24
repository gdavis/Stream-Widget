import StreamEvents
import SwiftUI

struct WidgetView: View {
    let widget: WidgetController
    let events: EventManager
    let promos: PromosModel

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: widget.radius, style: .circular)
        VStack(spacing: 14) {
            WidgetHeader(events: events, promos: promos)
            Rectangle().fill(.white.opacity(0.2)).frame(height: 1)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { widget.headerBottom = $0 }
            WidgetPanes(widget: widget, events: events)
        }
        .modifier(WidgetText())
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .frame(minWidth: 350, minHeight: 180 * max(1, widget.textScale))
        .background(Color.widget.opacity(widget.opacity), in: shape)
        .overlay {
            if let entry = widget.spotlight.entry {
                let current = events.events.last { $0.id == entry.id && !$0.isHidden }
                SpotlightView(
                    spotlight: widget.spotlight,
                    entry: current ?? entry,
                    isVisible: current != nil
                )
            }
        }
        .overlay { ConfettiOverlay(widget: widget) }
        .clipShape(shape)
        .environment(\.widgetFont, widget.font)
        .environment(\.widgetScale, widget.textScale)
    }
}

/// The widget's standard text style.
struct WidgetText: ViewModifier {
    static let size: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .widgetFont(size: Self.size, weight: .medium)
            .foregroundStyle(.white)
    }
}

extension Color {
    static let widget = Color(red: 0.045, green: 0.066, blue: 0.105)
}

private struct WidgetHeader: View {
    /// The narrowest header that still has room for the capsule between the title and the status, at the usual text size.
    private static let minimumWidth: CGFloat = 480
    /// The space the title and the status take up on each side of the capsule, at the usual text size.
    private static let sideWidth: CGFloat = 144
    let events: EventManager
    let promos: PromosModel
    @Environment(\.widgetScale) private var scale
    @State private var hasRoom = false

    private var content: HeaderContent? {
        promos.currentLine.map(HeaderContent.promo) ?? events.topSupporter.map(HeaderContent.supporter)
    }

    private var status: (title: String, color: Color) {
        if events.isLive { return ("LIVE", .mint) }
        return events.isTesting ? ("TEST", .yellow) : ("OFFLINE", .orange)
    }

    var body: some View {
        let minimumWidth = Self.minimumWidth * scale
        HStack(spacing: 9 * scale) {
            Image(systemName: "chevron.right.2").foregroundStyle(.mint)
            Text("SESSION LOG").tracking(1.5).bold()
            Spacer()
            Circle()
                .fill(status.color)
                .frame(width: 7 * scale, height: 7 * scale)
            Text(status.title)
                .widgetFont(size: 11, weight: .semibold)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .overlay {
            if hasRoom {
                HeaderCapsule(content: content)
                    .padding(.horizontal, Self.sideWidth * scale)
            }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= minimumWidth } action: { hasRoom = $0 }
    }
}

private struct WidgetPanes: View {
    /// The narrowest widget that shows its panes side by side, at the usual text size.
    private static let minimumWidth: CGFloat = 480
    let widget: WidgetController
    let events: EventManager
    @Environment(\.widgetScale) private var scale
    @State private var isWide = true

    var body: some View {
        let minimumWidth = Self.minimumWidth * scale
        let layout = isWide ? AnyLayout(HStackLayout(spacing: 18)) : AnyLayout(VStackLayout(spacing: 14))
        layout {
            ForEach(widget.categories, id: \.self) { category in
                if category != widget.categories.first {
                    Rectangle()
                        .fill(.white.opacity(0.2))
                        .frame(width: isWide ? 1 : nil, height: isWide ? nil : 1)
                }
                WidgetPane(widget: widget, category: category, entries: events.feed.filter { $0.category == category })
            }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= minimumWidth } action: { isWide = $0 }
    }
}

private struct WidgetPane: View {
    let widget: WidgetController
    let category: StreamEvent.Category
    let entries: [StreamEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if widget.categories.count > 1 {
                Text(category.title)
                    .textCase(.uppercase)
                    .widgetFont(size: 11, weight: .semibold)
                    .tracking(1.2)
                    .foregroundStyle(.white.opacity(0.6))
            }
            if entries.isEmpty {
                Text(category == .project ? "Waiting for milestones…" : "Waiting for chat…")
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                WidgetFeed(widget: widget, category: category, entries: entries)
            }
        }
    }
}
