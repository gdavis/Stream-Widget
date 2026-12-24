import CoreTransferable
import OSLog
import StreamEvents
import SwiftUI

struct WidgetView: View {
    private static let minimumScale: CGFloat = 0.4
    let widget: WidgetController
    let events: EventManager
    let promos: PromosModel
    let artwork: WidgetArtwork

    var body: some View {
        GeometryReader { geometry in
            let scale = geometry.size.width / WidgetLayout.canvas.width
            ZStack(alignment: .topLeading) {
                ArtworkLayers(artwork: artwork, backdropRadius: widget.backdropRadius, scale: scale)
                ForEach(StreamEvent.Category.allCases, id: \.self) { category in
                    WidgetColumn(widget: widget, category: category, entries: events.feed.filter { $0.category == category })
                        .placed(in: WidgetLayout.column(for: category), scale: scale)
                }
                WidgetSpotlight(spotlight: widget.spotlight, events: events, scale: scale)
                WidgetCapsule(events: events, promos: promos, scale: scale)
                ConfettiOverlay(widget: widget)
            }
        }
        .modifier(WidgetText())
        .frame(minWidth: WidgetLayout.canvas.width * Self.minimumScale, minHeight: WidgetLayout.canvas.height * Self.minimumScale)
        .clipped()
        .dropDestination(for: DroppedImage.self) { images, _ in replaceBackdrop(with: images.first) }
        .environment(\.widgetFont, widget.font)
        .environment(\.widgetScale, widget.textScale)
        .environment(\.streamerName, widget.streamerName)
    }

    /// Failures only beep and get logged, since viewers would see anything shown here.
    private func replaceBackdrop(with image: DroppedImage?) {
        do {
            guard let image else { throw WidgetArtwork.Problem.unreadable }
            try artwork.choose(image.data, for: .backdrop)
        } catch {
            NSSound.beep()
            Logger(subsystem: "local.streamwidget.StreamWidget", category: "Overlay")
                .error("Couldn’t use the dropped image: \(error.localizedDescription)")
        }
    }
}

/// An image file, or an image from another app, in its original format.
private struct DroppedImage: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .image) { DroppedImage(data: $0) }
    }
}

/// The widget's standard text style.
struct WidgetText: ViewModifier {
    static let size: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .widgetFont(size: Self.size, weight: .regular)
            .foregroundStyle(.white)
    }
}

extension EnvironmentValues {
    /// The name shown on the streamer's own messages.
    @Entry var streamerName = ""
}

private struct ArtworkLayers: View {
    let artwork: WidgetArtwork
    let backdropRadius: CGFloat
    let scale: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            layer(.background)
            if let backdrop = artwork.image(for: .backdrop) {
                Image(nsImage: backdrop)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .placed(in: WidgetLayout.backdrop, scale: scale, alignment: .center)
                    .clipShape(BackdropShape(radius: backdropRadius, scale: scale))
            }
            layer(.foreground)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func layer(_ layer: WidgetArtwork.Layer) -> some View {
        if let image = artwork.image(for: layer) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .placed(in: CGRect(origin: .zero, size: WidgetLayout.canvas), scale: scale)
        }
    }
}

/// The backdrop's area on the artwork, rounded where it meets the widget's corner.
private struct BackdropShape: Shape {
    let radius: CGFloat
    let scale: CGFloat

    func path(in rect: CGRect) -> Path {
        let area = WidgetLayout.backdrop.applying(CGAffineTransform(scaleX: scale, y: scale))
        return UnevenRoundedRectangle(topLeadingRadius: radius * scale, style: .circular).path(in: area)
    }
}

private struct WidgetColumn: View {
    let widget: WidgetController
    let category: StreamEvent.Category
    let entries: [StreamEvent]

    var body: some View {
        if entries.isEmpty {
            Text(category == .project ? "Waiting for milestones…" : "Waiting for chat…")
                .foregroundStyle(.widgetSecondary)
                .padding(.horizontal, 8)
        } else {
            WidgetFeed(widget: widget, category: category, entries: entries)
        }
    }
}

private struct WidgetSpotlight: View {
    let spotlight: Spotlight
    let events: EventManager
    let scale: CGFloat

    var body: some View {
        if let entry = spotlight.entry {
            let current = events.events.last { $0.id == entry.id && !$0.isHidden }
            let radius = WidgetLayout.panelRadius * scale
            SpotlightView(spotlight: spotlight, entry: current ?? entry, isVisible: current != nil)
                .clipShape(.rect(topLeadingRadius: radius, topTrailingRadius: radius, style: .circular))
                .placed(in: WidgetLayout.panel, scale: scale)
        }
    }
}

private struct WidgetCapsule: View {
    let events: EventManager
    let promos: PromosModel
    let scale: CGFloat

    private var content: HeaderContent? {
        promos.currentLine.map(HeaderContent.promo) ?? events.topSupporter.map(HeaderContent.supporter)
    }

    var body: some View {
        HeaderCapsule(content: content)
            .frame(maxWidth: WidgetLayout.capsuleMaxWidth * scale)
            .position(x: WidgetLayout.capsuleCenter.x * scale, y: WidgetLayout.capsuleCenter.y * scale)
    }
}
