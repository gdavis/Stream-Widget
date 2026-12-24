import AppKit
import Observation

/// The images the widget is drawn on. Picked files are copied, so moving the originals changes nothing.
@MainActor
@Observable
final class WidgetArtwork {
    enum Layer: String, CaseIterable {
        case backdrop, foreground, background
    }

    enum Problem: LocalizedError {
        case unreadable
        case wrongShape

        var errorDescription: String? {
            switch self {
            case .unreadable:
                "That file isn’t an image Stream Widget can read."
            case .wrongShape:
                "That image doesn’t match the widget’s shape. Export it at \(WidgetArtwork.exportSize)."
            }
        }
    }

    nonisolated static let exportSize = "\(Int(WidgetLayout.canvas.width * 2)) × \(Int(WidgetLayout.canvas.height * 2)) pixels"
    nonisolated static let idealBackdropSize = "\(Int(WidgetLayout.backdrop.width)) × \(Int(WidgetLayout.backdrop.height)) pt"
    private static let folder = URL.applicationSupportDirectory.appending(path: "Stream Widget/Artwork", directoryHint: .isDirectory)
    /// How far an image's proportions can be off, which leaves room for rounding to whole pixels.
    private static let tolerance = 0.01
    private var picked: [Layer: NSImage] = [:]

    init() {
        for layer in Layer.allCases {
            picked[layer] = (try? Data(contentsOf: Self.file(for: layer))).flatMap(NSImage.init(data:))
        }
    }

    func image(for layer: Layer) -> NSImage? { picked[layer] ?? layer.standard }

    func isPicked(_ layer: Layer) -> Bool { picked[layer] != nil }

    func choose(_ url: URL, for layer: Layer) throws {
        try choose(Data(contentsOf: url), for: layer)
    }

    func choose(_ data: Data, for layer: Layer) throws {
        guard let image = NSImage(data: data), image.size.width > 0, image.size.height > 0 else { throw Problem.unreadable }
        let proportions = (image.size.width / image.size.height) / (WidgetLayout.canvas.width / WidgetLayout.canvas.height)
        guard layer == .backdrop || abs(proportions - 1) <= Self.tolerance else { throw Problem.wrongShape }
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        try data.write(to: Self.file(for: layer), options: .atomic)
        picked[layer] = image
    }

    func reset(_ layer: Layer) throws {
        try FileManager.default.removeItem(at: Self.file(for: layer))
        picked[layer] = nil
    }

    private static func file(for layer: Layer) -> URL { folder.appending(path: layer.rawValue) }
}

private extension WidgetArtwork.Layer {
    /// The image built into the app. There's none for the backdrop, which shows the background instead.
    var standard: NSImage? {
        switch self {
        case .background: NSImage(resource: .widgetBackground)
        case .foreground: NSImage(resource: .widgetForeground)
        case .backdrop: nil
        }
    }
}
