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
    private static let timestamp = Date.VerbatimFormatStyle(
        format: "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
        timeZone: .current,
        calendar: .current
    )

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            EventIcon(event: entry).frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.message).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Text(entry.sender).foregroundStyle(entry.style.color).lineLimit(1)
                    Text(entry.timestamp, format: Self.timestamp).foregroundStyle(.white.opacity(0.6))
                }
                .font(.system(size: 11, weight: .medium, design: .monospaced))
            }
        }
    }
}

private struct ChatRow: View {
    private static let colors: [Color] = [.pink, .orange, .yellow, .green, .mint, .cyan, .blue, .purple]
    let entry: StreamEvent

    private var color: Color {
        let total = entry.sender.unicodeScalars.reduce(UInt32(0)) { $0 &+ $1.value }
        return Self.colors[Int(total) % Self.colors.count]
    }

    var body: some View {
        Text("\(Text(entry.sender).bold().foregroundStyle(color)) \(entry.message)")
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct CommunityEventRow: View {
    let entry: StreamEvent

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            EventIcon(event: entry)
            Text(entry.message).bold().fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(entry.style.color)
    }
}
