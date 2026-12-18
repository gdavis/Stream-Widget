import AppKit
import Observation
import QuartzCore

@MainActor
@Observable
final class FrameMeter: NSObject {
    var target = 60 {
        didSet { configureRate() }
    }
    private(set) var count = 0
    private(set) var rate: Double?
    private(set) var phase = 0.0

    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var sampleStart = 0.0
    @ObservationIgnored private var sampleCount = 0
    @ObservationIgnored private var nextTick = 0.0

    func start(in window: NSWindow) {
        link = window.displayLink(target: self, selector: #selector(tick))
        configureRate()
        link?.add(to: .main, forMode: .common)
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    private func configureRate() {
        let fps = Float(target)
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: fps, maximum: fps, preferred: fps)
        nextTick = 0
        rate = nil
    }

    @objc private func tick(_ sender: CADisplayLink) {
        let time = sender.targetTimestamp
        let interval = 1.0 / Double(target)
        // the display can deliver callbacks faster than the requested cadence
        guard time + 0.001 >= nextTick else { return }
        if nextTick == 0 || time - nextTick > 1 {
            nextTick = time
            sampleStart = time
            sampleCount = count
            rate = nil
        }
        nextTick += (floor(max(0, time - nextTick) / interval) + 1) * interval
        if time - sampleStart >= 1 {
            rate = Double(count - sampleCount) / (time - sampleStart)
            sampleStart = time
            sampleCount = count
        }
        count += 1
        phase = time.truncatingRemainder(dividingBy: 2) / 2
    }
}
