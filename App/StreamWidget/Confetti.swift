import AppKit
import StreamEvents
import SwiftUI

enum Confetti {
    /// The kinds of event that set off confetti.
    static let triggers: Set<StreamEvent.Kind> = [.subscription, .giftedSubscription, .cheer, .charity]
    /// The most subs Twitch lets a viewer gift at once.
    static let maxBursts = 100

    /// How many bursts an event sets off. Gifted subs get one for each gift.
    static func bursts(for event: StreamEvent) -> Int {
        guard triggers.contains(event.kind) else { return 0 }
        guard event.kind == .giftedSubscription else { return 1 }
        return min(max(giftCount(in: event.message) ?? 1, 1), maxBursts)
    }

    /// Reads the count from Twitch's wording, such as "is gifting 5 Tier 1 Subs to the community". A single gift has none.
    private static func giftCount(in message: String) -> Int? {
        let words = message.split(separator: " ")
        guard let index = words.firstIndex(of: "gifting"), words.indices.contains(index + 1) else { return nil }
        return Int(words[index + 1])
    }
}

/// Confetti that bursts out each time its burst count goes up.
struct ConfettiOverlay: View {
    let widget: WidgetController

    var body: some View {
        ConfettiLayer(burst: widget.confettiBurst, bursts: widget.confettiBursts, isEnabled: widget.showsConfetti)
            .allowsHitTesting(false)
    }
}

private struct ConfettiLayer: NSViewRepresentable {
    let burst: Int
    let bursts: Int
    let isEnabled: Bool

    func makeNSView(context: Context) -> ConfettiView {
        ConfettiView(playedBurst: burst)
    }

    func updateNSView(_ view: ConfettiView, context: Context) {
        if isEnabled { view.play(burst, bursts: bursts) } else { view.stop() }
    }
}

/// Hands each piece's flight to macOS, which animates it without the app redrawing anything.
///
/// Speeds and gravity scale with the widget's size, so a small widget gets the same burst as a large one.
private final class ConfettiView: NSView {
    /// Where a burst goes off and which directions it throws pieces in.
    private struct Popper {
        let origin: CGPoint
        let angles: Range<CGFloat>
        let pieces: Int
    }

    private static let duration: TimeInterval = 2.8
    /// How long the pieces fade out at the end, so none of them vanish while still in view.
    private static let fadeDuration: TimeInterval = 0.5
    /// How long to wait between the bursts of one event, so a bigger gift plays for longer.
    private static let gap: TimeInterval = 0.18
    private static let steps = 60
    /// How quickly the air slows a piece, per second.
    private static let drag: CGFloat = 3
    /// Gravity, in widget heights per second squared.
    private static let gravity: CGFloat = 1.9
    /// How hard pieces are thrown sideways, in widget widths per second.
    private static let spread: CGFloat = 1.3
    /// How hard pieces are thrown upward, in distances from the burst to the top edge per second.
    private static let lift: CGFloat = 7.5
    /// How much of that force pieces thrown downward get.
    private static let downwardShare: CGFloat = 0.3
    private static let colors: [NSColor] = [.systemMint, .systemPink, .systemCyan, .systemPurple, .systemYellow, .systemOrange]
    private var playedBurst: Int
    /// Goes up when confetti is stopped, which ends the bursts still waiting to go off.
    private var generation = 0

    init(playedBurst: Int) {
        self.playedBurst = playedBurst
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) isn't supported")
    }

    // clicks belong to the widget window, which looks for the view under the mouse
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func play(_ burst: Int, bursts: Int) {
        guard burst != playedBurst else { return }
        playedBurst = burst
        guard bounds.height > 0 else { return }
        let generation = generation
        Task { [weak self] in
            for _ in 0..<bursts {
                guard let self, generation == self.generation else { return }
                launch(bursts == 1 ? bottomCenter : anywhere)
                try? await Task.sleep(for: .seconds(Self.gap))
            }
        }
    }

    /// Ends the confetti that's falling and the bursts still to come.
    func stop() {
        generation += 1
        layer?.sublayers?.forEach { $0.removeFromSuperlayer() }
    }

    /// One burst, thrown upward from the middle of the bottom edge.
    private var bottomCenter: Popper {
        Popper(origin: CGPoint(x: bounds.midX, y: 0), angles: 0.04 * .pi..<0.96 * .pi, pieces: 100)
    }

    /// One of several bursts, thrown in every direction from a spot well inside the widget.
    private var anywhere: Popper {
        let origin = CGPoint(
            x: CGFloat.random(in: bounds.width * 0.1...bounds.width * 0.9),
            y: CGFloat.random(in: bounds.height * 0.15...bounds.height * 0.85)
        )
        return Popper(origin: origin, angles: 0..<2 * .pi, pieces: 60)
    }

    private func launch(_ popper: Popper) {
        guard let root = layer else { return }
        let pieces = (0..<popper.pieces).map { _ in makePiece(from: popper) }
        for piece in pieces { root.addSublayer(piece) }
        Task {
            try? await Task.sleep(for: .seconds(Self.duration + 0.1))
            for piece in pieces { piece.removeFromSuperlayer() }
        }
    }

    private func makePiece(from popper: Popper) -> CALayer {
        let isRound = Bool.random()
        let width = CGFloat.random(in: 6...10)
        let piece = CALayer()
        piece.bounds = CGRect(x: 0, y: 0, width: width, height: isRound ? width : width * 0.6)
        piece.cornerRadius = isRound ? width / 2 : 1
        piece.backgroundColor = Self.colors.randomElement()?.cgColor
        piece.position = popper.origin

        let flight = CAKeyframeAnimation(keyPath: "position")
        flight.values = trajectory(from: popper)

        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = CGFloat.random(in: 2...6) * .pi * (Bool.random() ? 1 : -1)

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 0]
        fade.keyTimes = [0, 1 - Self.fadeDuration / Self.duration, 1].map { NSNumber(value: $0) }

        for animation in [flight, spin, fade] {
            animation.duration = Self.duration
            animation.fillMode = .forwards
            animation.isRemovedOnCompletion = false
            piece.add(animation, forKey: animation.keyPath)
        }
        return piece
    }

    /// Where a piece is at each step after being thrown out of the burst, slowed by the air and pulled down by gravity.
    private func trajectory(from popper: Popper) -> [NSValue] {
        let angle = CGFloat.random(in: popper.angles)
        let power = CGFloat.random(in: 0.35...1)
        // a burst near the top still gets enough force to rise a little
        let reach = max(bounds.height - popper.origin.y, bounds.height * 0.4)
        // NOTE: A layer's y axis points up, so a positive vertical speed rises.
        var speed = CGPoint(
            x: cos(angle) * power * Self.spread * bounds.width,
            y: sin(angle) * power * Self.lift * reach * (sin(angle) > 0 ? 1 : Self.downwardShare)
        )
        let step = Self.duration / TimeInterval(Self.steps)
        let slowing = exp(-Self.drag * step)
        let pull = Self.gravity * bounds.height * step
        var point = popper.origin
        var points = [NSValue(point: point)]
        for _ in 0..<Self.steps {
            point.x += speed.x * step
            point.y += speed.y * step
            speed.x *= slowing
            speed.y = speed.y * slowing - pull
            points.append(NSValue(point: point))
        }
        return points
    }
}
