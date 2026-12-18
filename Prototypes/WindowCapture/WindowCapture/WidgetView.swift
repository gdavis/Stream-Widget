import SwiftUI

struct WidgetView: View {
    let widget: WidgetController

    var body: some View {
        let pane = RoundedRectangle(cornerRadius: widget.radius, style: .circular)
        VStack(spacing: 14) {
            LogHeader(simulation: widget.simulation)
            LogRows(entries: widget.simulation.entries)
            MotionRuler(meter: widget.meter)
        }
        .font(.system(size: 13, weight: .medium, design: .monospaced))
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .frame(minWidth: 380, minHeight: 230)
        .background(widget.background.opacity(widget.opacity), in: pane)
        .clipShape(pane)
        .allowsHitTesting(false)
        .task(id: widget.simulation.isRunning) {
            do {
                try await widget.simulation.run()
            } catch is CancellationError {
                return
            } catch {
                assertionFailure(error.localizedDescription)
            }
        }
    }
}

private struct LogHeader: View {
    let simulation: Simulation

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 9) {
                Image(systemName: "chevron.right.2").foregroundStyle(.mint)
                Text("SESSION LOG").tracking(1.5).bold()
                Spacer()
                Circle()
                    .fill(simulation.isRunning ? Color.mint : .orange)
                    .frame(width: 7, height: 7)
                Text(simulation.isRunning ? "SIMULATED" : "PAUSED")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.75))
            }
            GeometryReader { geometry in
                Capsule()
                    .fill(.white.opacity(0.15))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(.mint)
                            .frame(width: geometry.size.width * simulation.progress)
                    }
            }
            .frame(height: 3)
        }
    }
}

private struct LogRows: View {
    let entries: [Simulation.Entry]
    private static let timestamp = Date.VerbatimFormatStyle(
        format: "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)",
        timeZone: .current,
        calendar: .current
    )

    var body: some View {
        GeometryReader { geometry in
            let capacity = max(0, Int(geometry.size.height / 30))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(entries.suffix(capacity)) { entry in
                    HStack(spacing: 12) {
                        Text(entry.time, format: Self.timestamp)
                            .foregroundStyle(.white.opacity(0.6))
                        Image(systemName: entry.source.icon)
                            .frame(width: 16)
                            .foregroundStyle(entry.source.color)
                        if geometry.size.width >= 440 {
                            Text(entry.source.rawValue)
                                .frame(width: 56, alignment: .leading)
                                .foregroundStyle(entry.source.color)
                        }
                        Text(entry.message)
                    }
                    .lineLimit(1)
                    .frame(height: 30)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .clipped()
        }
    }
}

private struct MotionRuler: View {
    let meter: FrameMeter

    var body: some View {
        VStack(spacing: 9) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle().fill(.white.opacity(0.22)).frame(height: 1)
                    HStack(spacing: 0) {
                        ForEach(0..<21) { index in
                            Rectangle().fill(.white.opacity(0.55))
                                .frame(width: 1, height: index.isMultiple(of: 5) ? 10 : 5)
                            if index < 20 { Spacer(minLength: 0) }
                        }
                    }
                    Capsule().fill(.mint)
                        .frame(width: 6, height: 14)
                        .offset(x: (geometry.size.width - 6) * meter.phase)
                }
            }
            .frame(height: 14)
            HStack {
                Text("FRAME \(meter.count, format: .number.grouping(.never))")
                Spacer()
                if let rate = meter.rate {
                    Text("\(rate, format: .number.precision(.fractionLength(1))) updates/s")
                        .foregroundStyle(.mint)
                } else {
                    Text("Sampling…")
                }
                Spacer()
                Text("\(meter.target) FPS target")
            }
            .font(.system(size: 12, weight: .medium, design: .monospaced))
            .foregroundStyle(.white.opacity(0.8))
        }
    }
}
