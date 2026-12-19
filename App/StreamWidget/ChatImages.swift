import AppKit
import Observation
import StreamEvents

/// Downloads emotes and badges from Twitch and keeps them while the app is open.
@MainActor
@Observable
final class ChatImages {
    private static let emotes = URL(string: "https://static-cdn.jtvnw.net/emoticons/v2")!
    /// Each picture at the size it's shown. Animated emotes have a blank one, which leaves a gap for their animation.
    private(set) var images: [URL: NSImage] = [:]
    private(set) var animations: [URL: EmoteAnimation] = [:]
    /// Where to find each badge's picture, by names such as `subscriber/12`. Twitch only lists these for a signed-in account.
    var badges: [String: URL] = [:]
    @ObservationIgnored private var loading: Set<URL> = []

    /// The address of an emote's animated version, or its still one if it has no other.
    static func emote(_ id: String, isLarge: Bool = false) -> URL {
        emotes.appending(component: id).appending(path: isLarge ? "default/dark/3.0" : "default/dark/2.0")
    }

    func image(_ url: URL, scale: CGFloat) -> NSImage? {
        guard let image = images[url], scale != 1, let copy = image.copy() as? NSImage else { return images[url] }
        copy.size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        return copy
    }

    func load(_ urls: [URL], height: CGFloat) async {
        for url in urls where images[url] == nil && loading.insert(url).inserted {
            defer { loading.remove(url) }
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let image = NSImage(data: data), image.size.height > 0 else { continue }
            image.size = NSSize(width: height * image.size.width / image.size.height, height: height)
            let animation = EmoteAnimation(data: data)
            animations[url] = animation
            images[url] = animation == nil ? image : NSImage(size: image.size, flipped: false) { _ in true }
        }
    }
}
