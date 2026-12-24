import SwiftUI
import UniformTypeIdentifiers

/// Where the streamer picks the images the widget is drawn on.
struct ArtworkSection: View {
    @Bindable var widget: WidgetController
    let artwork: WidgetArtwork
    @State private var layer = WidgetArtwork.Layer.background
    @State private var isChoosing = false
    @State private var errorMessage: String?

    var body: some View {
        Section("Artwork") {
            ForEach(WidgetArtwork.Layer.allCases, id: \.self) { layer in
                ArtworkRow(layer: layer, image: artwork.image(for: layer), isPicked: artwork.isPicked(layer)) {
                    self.layer = layer
                    isChoosing = true
                } reset: {
                    attempt { try artwork.reset(layer) }
                }
                if layer == .backdrop {
                    PointSlider(title: "Backdrop corner radius", value: $widget.backdropRadius, range: 0...80)
                }
            }
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.image]) { result in
            attempt { try artwork.choose(result.get(), for: layer) }
        }
    }

    private func attempt(_ change: () throws -> Void) {
        do {
            try change()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct ArtworkRow: View {
    let layer: WidgetArtwork.Layer
    let image: NSImage?
    let isPicked: Bool
    let choose: () -> Void
    let reset: () -> Void

    var body: some View {
        LabeledContent {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 120, height: 32)
                    .accessibilityHidden(true)
            }
            Button("Choose…", action: choose)
                .accessibilityLabel("Choose \(layer.title.lowercased())")
            Button(layer == .backdrop ? "Remove" : "Reset", action: reset)
                .disabled(!isPicked)
                .accessibilityLabel(layer == .backdrop ? "Remove backdrop" : "Reset \(layer.title.lowercased())")
        } label: {
            Text(layer.title)
            Text(layer.explanation)
        }
    }
}

private extension WidgetArtwork.Layer {
    var title: String { rawValue.capitalized }

    var explanation: String {
        switch self {
        case .background: "Fills the widget behind everything. Export it at \(WidgetArtwork.exportSize)."
        case .backdrop: "Shows around you, behind the message panel. Ideal size: \(WidgetArtwork.idealBackdropSize). Other shapes are cropped to fill."
        case .foreground: "The message panel, transparent everywhere else. Export it at \(WidgetArtwork.exportSize)."
        }
    }
}
