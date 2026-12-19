import ImageIO
import SwiftUI

/// The frames of an animated emote, which play in a loop.
struct EmoteAnimation {
    private let frames: [CGImage]
    /// When each frame ends, in seconds from the start of the loop.
    private let ends: [TimeInterval]
    private let duration: TimeInterval

    /// Fails for pictures with a single frame.
    init?(data: Data) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        var frames: [CGImage] = []
        var ends: [TimeInterval] = []
        for index in 0..<CGImageSourceGetCount(source) {
            guard let frame = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            frames.append(frame)
            ends.append((ends.last ?? 0) + Self.duration(of: index, in: source))
        }
        guard frames.count > 1, let duration = ends.last else { return nil }
        self.frames = frames
        self.ends = ends
        self.duration = duration
    }

    @MainActor
    func play(in layer: CALayer) {
        let playback = CAKeyframeAnimation(keyPath: #keyPath(CALayer.contents))
        playback.values = frames
        playback.keyTimes = ([0] + ends).map { NSNumber(value: $0 / duration) }
        playback.calculationMode = .discrete
        playback.duration = duration
        playback.repeatCount = .infinity
        playback.isRemovedOnCompletion = false
        // a shared start keeps copies of an emote in step, and zero would mean the moment each one is added
        playback.beginTime = 0.0001
        layer.contents = frames.first
        layer.add(playback, forKey: playback.keyPath)
    }

    private static func duration(of index: Int, in source: CGImageSource) -> TimeInterval {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let duration = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? TimeInterval ?? 0
        // browsers slow down GIFs that ask for almost no delay, and emotes are made to look right there
        return duration > 0.01 ? duration : 0.1
    }
}

/// Marks an emote in a message, so its animation can be placed over it.
struct EmoteAttribute: TextAttribute {
    let url: URL
}

/// Plays the animated emotes in a message, over the gaps left for them in its text.
struct AnimatedMessage: View {
    private struct Spot {
        let url: URL
        let animation: EmoteAnimation
        let frame: CGRect
    }

    let text: Text
    let animations: [URL: EmoteAnimation]

    var body: some View {
        text.overlayPreferenceValue(Text.LayoutKey.self) { layouts in
            GeometryReader { geometry in
                ForEach(Array(spots(in: layouts, geometry).enumerated()), id: \.offset) { _, spot in
                    EmotePlayer(animation: spot.animation)
                        .id(spot.url)
                        .frame(width: spot.frame.width, height: spot.frame.height)
                        .position(x: spot.frame.midX, y: spot.frame.midY)
                }
            }
            .allowsHitTesting(false)
        }
    }

    private func spots(in layouts: Text.LayoutKey.Value, _ geometry: GeometryProxy) -> [Spot] {
        layouts.flatMap { layout in
            let origin = geometry[layout.origin]
            return layout.layout.joined().compactMap { run -> Spot? in
                guard let url = run[EmoteAttribute.self]?.url, let animation = animations[url] else { return nil }
                return Spot(url: url, animation: animation, frame: run.typographicBounds.rect.offsetBy(dx: origin.x, dy: origin.y))
            }
        }
    }
}

/// Hands an emote's frames to macOS, which plays them without the app redrawing anything.
private struct EmotePlayer: NSViewRepresentable {
    let animation: EmoteAnimation

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let layer = CALayer()
        view.layer = layer
        view.wantsLayer = true
        animation.play(in: layer)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
