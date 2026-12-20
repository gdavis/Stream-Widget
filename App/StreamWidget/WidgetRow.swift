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

private struct ProjectRow: View {
    let entry: StreamEvent
    @Environment(\.widgetScale) private var scale
    private static let timestamp = Date.VerbatimFormatStyle(
        format: "\(hour: .defaultDigits(clock: .twelveHour, hourCycle: .oneBased)):\(minute: .twoDigits) \(dayPeriod: .standard(.abbreviated))",
        timeZone: .current,
        calendar: .current
    )

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10 * scale) {
            EventIcon(event: entry).frame(width: 22 * scale)
            VStack(alignment: .leading, spacing: 3 * scale) {
                Text(entry.message).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8 * scale) {
                    Text(entry.sender).foregroundStyle(entry.style.color).lineLimit(1)
                    if let project = entry.project {
                        Text(project).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                    }
                    Text(entry.timestamp, format: Self.timestamp).foregroundStyle(.white.opacity(0.6))
                    TaskStatus(event: entry).lineLimit(1)
                }
                .font(.system(size: 11 * scale, weight: .medium, design: .monospaced))
            }
        }
    }
}

private struct CommunityEventRow: View {
    /// The moments worth noticing mid-stream.
    private static let highlighted: Set<StreamEvent.Kind> = [.raid, .giftedSubscription, .hypeTrain]
    let entry: StreamEvent
    @Environment(\.widgetScale) private var scale

    private var isHighlighted: Bool { Self.highlighted.contains(entry.kind) }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8 * scale) {
            EventIcon(event: entry).frame(width: 24 * scale)
            Text(entry.message).bold().fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(isHighlighted ? .white : entry.style.color)
        .modifier(Highlight(color: isHighlighted ? entry.style.color : nil))
    }
}
