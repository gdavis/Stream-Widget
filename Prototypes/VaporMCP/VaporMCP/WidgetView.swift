import SwiftUI
import StreamServer

struct WidgetView: View {
    let model: DashboardModel

    var body: some View {
        let pane = RoundedRectangle(cornerRadius: model.radius, style: .circular)
        VStack(spacing: 14) {
            HStack(spacing: 9) {
                Image(systemName: "chevron.right.2").foregroundStyle(.mint)
                Text("SESSION LOG").tracking(1.5).bold()
                Spacer()
                Circle()
                    .fill(model.state == .listening ? Color.mint : .orange)
                    .frame(width: 7, height: 7)
                Text(model.state == .listening ? "LIVE" : "OFFLINE")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
            }
            Rectangle().fill(.white.opacity(0.2)).frame(height: 1)
            if model.entries.isEmpty {
                Text("Waiting for milestones…")
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(model.entries.suffix(40)) { entry in
                            MilestoneRow(entry: entry)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .defaultScrollAnchor(.bottom)
                .scrollDisabled(true)
                .scrollIndicators(.hidden)
                .animation(.easeOut(duration: 0.22), value: model.entries.last?.id)
            }
        }
        .font(.system(size: 14, weight: .medium, design: .monospaced))
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .frame(minWidth: 350, minHeight: 180)
        .background(Color(red: 0.045, green: 0.066, blue: 0.105).opacity(model.opacity), in: pane)
        .clipShape(pane)
    }
}

private struct MilestoneRow: View {
    let entry: Milestone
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
            Image(systemName: "terminal").foregroundStyle(.mint)
            Text(entry.message).fixedSize(horizontal: false, vertical: true)
        }
    }
}
