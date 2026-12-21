import StreamEvents
import SwiftUI

struct WidgetView: View {
    let widget: WidgetController
    let events: EventManager

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: widget.radius, style: .circular)
        VStack(spacing: 14) {
            WidgetHeader(events: events)
            Rectangle().fill(.white.opacity(0.2)).frame(height: 1)
            WidgetPanes(widget: widget, events: events)
        }
        .modifier(WidgetText())
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .frame(minWidth: 350, minHeight: 180)
        .background(Color.widget.opacity(widget.opacity), in: shape)
        .overlay {
            if let entry = widget.spotlight.entry {
                let current = events.events.last { $0.id == entry.id && !$0.isHidden }
                SpotlightView(
                    spotlight: widget.spotlight,
                    entry: current ?? entry,
                    lineLimit: widget.lineLimit(for: entry.category),
                    isVisible: current != nil
                )
            }
        }
        .overlay { ConfettiOverlay(widget: widget) }
        .clipShape(shape)
    }
}

/// The widget's standard text style.
struct WidgetText: ViewModifier {
    static let size: CGFloat = 14
    @Environment(\.widgetScale) private var scale

    func body(content: Content) -> some View {
        content
            .font(.system(size: Self.size * scale, weight: .medium, design: .monospaced))
            .foregroundStyle(.white)
    }
}

extension EnvironmentValues {
    /// How much larger than usual to draw a widget row.
    @Entry var widgetScale: CGFloat = 1
}

extension Color {
    static let widget = Color(red: 0.045, green: 0.066, blue: 0.105)
}

private struct WidgetHeader: View {
    /// The narrowest header that still has room for the supporter's name between the title and the status.
    private static let minimumWidth: CGFloat = 480
    /// The space the title and the status take up on each side of the supporter.
    private static let sideWidth: CGFloat = 144
    let events: EventManager
    @State private var hasRoom = false

    private var status: (title: String, color: Color) {
        if events.isLive { return ("LIVE", .mint) }
        return events.isTesting ? ("TEST", .yellow) : ("OFFLINE", .orange)
    }

    var body: some View {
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
        .overlay {
            if hasRoom, let supporter = events.topSupporter {
                SupporterLabel(supporter: supporter)
                    .id(supporter)
                    .padding(.horizontal, Self.sideWidth)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: events.topSupporter)
        .onGeometryChange(for: Bool.self) { $0.size.width >= Self.minimumWidth } action: { hasRoom = $0 }
    }
}

private struct SupporterLabel: View {
    let supporter: TopSupporter

    private var total: Text {
        if let count = supporter.giftCount {
            return Text(" \(count)x").foregroundStyle(.yellow)
        }
        if let cents = supporter.donatedCents {
            return Text(" \((Decimal(cents) / 100).formatted(.currency(code: "USD")))").foregroundStyle(.yellow)
        }
        return Text("")
    }

    var body: some View {
        Text("\(Text(supporter.title.label.uppercased() + ":").foregroundStyle(.white.opacity(0.6))) \(Text(supporter.name).bold().foregroundStyle(.mint))\(total)")
            .tracking(1.2)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(.mint.opacity(0.15), in: .capsule)
    }
}

private struct WidgetPanes: View {
    let widget: WidgetController
    let events: EventManager
    @State private var isWide = true

    var body: some View {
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
        .onGeometryChange(for: Bool.self) { $0.size.width >= 480 } action: { isWide = $0 }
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
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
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
