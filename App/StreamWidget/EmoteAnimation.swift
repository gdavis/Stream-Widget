import ImageIO
import SwiftUI

/// The frames of an animated emote, which play in a loop.
struct EmoteAnimation {
    private let frames: [Image]
    /// When each frame ends, in seconds from the start of the loop.
    private let ends: [TimeInterval]

    /// Fails for pictures with a single frame.
    init?(data: Data) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        var frames: [Image] = []
        var ends: [TimeInterval] = []
        for index in 0..<CGImageSourceGetCount(source) {
            guard let frame = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            frames.append(Image(decorative: frame, scale: 1))
            ends.append((ends.last ?? 0) + Self.duration(of: index, in: source))
        }
        guard frames.count > 1 else { return nil }
        self.frames = frames
        self.ends = ends
    }

    /// The frame to show at a moment. Every copy of an emote shows the same one.
    func frame(at date: Date) -> Image {
        let position = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: ends[ends.count - 1])
        return frames[ends.firstIndex { position < $0 } ?? 0]
    }

    private static func duration(of index: Int, in source: CGImageSource) -> TimeInterval {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let duration = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? TimeInterval ?? 0
        // browsers slow down GIFs that ask for almost no delay, and emotes are made to look right there
        return duration > 0.01 ? duration : 0.1
    }
}

/// Marks an emote in a message, so its current frame can be drawn in its place.
struct EmoteAttribute: TextAttribute {
    let url: URL
}

/// Plays the animated emotes in a message while it's on screen.
struct AnimatedMessage: View {
    let text: Text
    let animations: [URL: EmoteAnimation]
    @State private var isVisible = true

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isVisible)) { timeline in
            text.textRenderer(EmoteRenderer(animations: animations, date: timeline.date))
        }
        .onScrollVisibilityChange(threshold: 0.01) { isVisible = $0 }
    }
}

/// Draws a message with each emote at its current frame. The text keeps its layout between frames.
private struct EmoteRenderer: TextRenderer {
    let animations: [URL: EmoteAnimation]
    let date: Date

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for run in layout.joined() {
            if let url = run[EmoteAttribute.self]?.url, let animation = animations[url] {
                context.draw(animation.frame(at: date), in: run.typographicBounds.rect)
            } else {
                context.draw(run)
            }
        }
    }
}
