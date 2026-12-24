import StreamEvents
import SwiftUI

struct WidgetRow: View {
    let entry: StreamEvent

    var body: some View {
        if entry.category == .project {
            ProjectRow(entry: entry)
        } else if entry.kind == .chat {
            ChatRow(entry: entry)
        } else {
            CommunityEventRow(entry: entry)
        }
    }
}

extension ShapeStyle where Self == Color {
    static var widgetLavender: Color { Color(hex: 0x8A86DD) }
    /// Text that matters less than the messages.
    static var widgetSecondary: Color { Color(hex: 0x9C9CA8) }
}

private struct ProjectRow: View {
    private static let timestamp = Date.VerbatimFormatStyle(
        format: "\(hour: .defaultDigits(clock: .twelveHour, hourCycle: .oneBased)):\(minute: .twoDigits)\(dayPeriod: .standard(.abbreviated))",
        timeZone: .current,
        calendar: .current
    )
    let entry: StreamEvent
    @Environment(\.widgetScale) private var scale
    @Environment(\.streamerName) private var streamerName

    /// Whose work it is: the streamer's own, or a project's.
    private var name: String {
        if entry.source == .manual, !streamerName.isEmpty { return streamerName }
        return entry.project ?? entry.sender
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8 * scale) {
            EventIcon(event: entry).frame(width: 24 * scale)
            Text(name)
                .bold()
                .foregroundStyle(entry.style.color)
                .lineLimit(1)
            Text(entry.message)
                .foregroundStyle(entry.status == .active ? .widgetSecondary : .white)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            TaskStatusIcon(status: entry.status)
                .frame(width: 24 * scale)
            Text(entry.timestamp.formatted(Self.timestamp).lowercased())
                .widgetFont(size: 15, weight: .regular)
                .foregroundStyle(.widgetSecondary)
                .fixedSize()
        }
        .padding(.leading, 8 * scale)
        .padding(.vertical, 1.5 * scale)
    }
}

/// How a task is going. Takes the same space without a status, so every row's time lines up.
private struct TaskStatusIcon: View {
    let status: StreamEvent.Status?

    private var icon: String {
        switch status {
        case .active, nil: "circle.dashed"
        case .completed: "checkmark.circle.fill"
        case .failed: "x.circle.fill"
        }
    }

    private var color: Color {
        switch status {
        case .active, nil: .widgetSecondary
        case .completed: Color(hex: 0x30C100)
        case .failed: Color(hex: 0xFF3030)
        }
    }

    private var label: String {
        switch status {
        case .active, nil: "Working"
        case .completed: "Done"
        case .failed: "Failed"
        }
    }

    var body: some View {
        Image(systemName: icon)
            .widgetFont(size: 19, weight: .regular)
            .symbolRenderingMode(.palette)
            .foregroundStyle(status == .active ? color : .white, color)
            .symbolEffect(.rotate, options: .repeat(.continuous).speed(0.5), isActive: status == .active)
            .opacity(status == nil ? 0 : 1)
            .accessibilityLabel(label)
            .accessibilityHidden(status == nil)
    }
}

private struct CommunityEventRow: View {
    let entry: StreamEvent
    @Environment(\.widgetScale) private var scale

    private var text: Text {
        if let note = entry.note { return Text("\(Text(entry.headline).bold())\n\(note)") }
        if entry.kind == .hypeTrain { return Text(entry.message).bold() }
        guard let author = entry.author, entry.message.hasPrefix(author) else { return Text(entry.message) }
        return Text("\(Text(author).bold())\(String(entry.message.dropFirst(author.count)))")
    }

    var body: some View {
        if entry.kind == .follow {
            content(spacing: 12).foregroundStyle(.widgetLavender).modifier(PlainRow())
        } else {
            content(spacing: 10).modifier(BorderedRow(edge: entry.rowColors.edge, fill: entry.rowColors.fill))
        }
    }

    private func content(spacing: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: spacing * scale) {
            EventIcon(event: entry)
                .widgetFont(size: 16, weight: .regular)
                .frame(width: 23 * scale)
            text
        }
    }
}

private extension StreamEvent {
    var rowColors: (edge: Color, fill: Color) {
        let dark = Color(hex: 0x221B35)
        return switch style {
        case .twitch(.giftedSubscription): (style.color, Color(hex: 0x5729A2).opacity(0.28))
        case .twitch(.subscription): (Color(hex: 0x50398D), dark)
        case .twitch(.raid): (style.color, Color(hex: 0x6D390A))
        case .twitch(.hypeTrain): (style.color, Color(hex: 0x7C5F0A))
        default: (style.color, dark)
        }
    }
}
