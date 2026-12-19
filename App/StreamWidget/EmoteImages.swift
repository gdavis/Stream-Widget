import AppKit
import Observation
import StreamEvents

/// Downloads emote pictures from Twitch and keeps them while the app is open.
@MainActor
@Observable
final class EmoteImages {
    private static let height: CGFloat = 20
    private static let folder = URL(string: "https://static-cdn.jtvnw.net/emoticons/v2")!
    private(set) var images: [String: NSImage] = [:]
    @ObservationIgnored private var loading: Set<String> = []

    func load(_ emotes: [ChatDetails.Emote]) async {
        for id in Set(emotes.map(\.id)) where images[id] == nil && loading.insert(id).inserted {
            defer { loading.remove(id) }
            let url = Self.folder.appending(component: id).appending(path: "static/dark/2.0")
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let image = NSImage(data: data), image.size.height > 0 else { continue }
            image.size = NSSize(width: Self.height * image.size.width / image.size.height, height: Self.height)
            images[id] = image
        }
    }
}
