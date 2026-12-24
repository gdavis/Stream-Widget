import StreamEvents
import SwiftUI

struct ChatRow: View {
    private static let emoteHeight: CGFloat = 25
    private static let badgeHeight: CGFloat = 20
    /// The most points the smaller version of an emote can fill before it looks blurry.
    private static let sharpEmoteHeight: CGFloat = 28
    let entry: StreamEvent
    @Environment(ChatImages.self) private var images
    @Environment(\.widgetScale) private var scale

    private var needsLargeEmotes: Bool { Self.emoteHeight * scale > Self.sharpEmoteHeight }
    private var isHighlighted: Bool { entry.chat?.isHighlighted == true }
    private var color: Color { entry.chat?.color.flatMap(Color.init(chatColor:)) ?? .widgetLavender }

    private var badges: [URL] { entry.chat?.badges?.compactMap { images.badges[$0] } ?? [] }
    private var emotes: [String] { entry.chat?.emotes.map(\.id) ?? [] }

    private var animations: [URL: EmoteAnimation] {
        emotes.map(address).reduce(into: [:]) { $0[$1] = images.animations[$1] }
    }

    /// The large version for a larger row, once it's downloaded.
    private func address(of emote: String) -> URL {
        let large = ChatImages.emote(emote, isLarge: true)
        return needsLargeEmotes && images.images[large] != nil ? large : ChatImages.emote(emote)
    }

    private var name: Text {
        let name = Text(entry.sender).bold().foregroundStyle(color)
        let pictures = badges.compactMap { images.image($0, scale: scale) }
        if !pictures.isEmpty {
            return pictures.reversed().reduce(name) { Text("\(Text(Image(nsImage: $1)).baselineOffset(-4 * scale)) \($0)") }
        }
        guard let role = entry.chat?.role else { return name }
        return Text("\(Text(Image(systemName: role.icon)).foregroundStyle(role.color)) \(name)")
    }

    private var message: Text {
        guard let chat = entry.chat else { return Text(entry.message) }
        return chat.fragments(of: entry.message).reduce(Text(verbatim: "")) { text, fragment in
            switch fragment {
            case .text(let words):
                return Text("\(text)\(words)")
            case .emote(let id, let name):
                let url = address(of: id)
                guard let image = images.image(url, scale: scale) else { return Text("\(text)\(name)") }
                let emote = Text(Image(nsImage: image)).baselineOffset(-6 * scale).accessibilityLabel(name)
                return Text("\(text)\(emote.customAttribute(EmoteAttribute(url: url)))")
            }
        }
    }

    var body: some View {
        Group {
            if isHighlighted {
                content.bold().modifier(BorderedRow(edge: Color(hex: 0xA562FF), fill: Color(hex: 0x623A98)))
            } else {
                content.modifier(PlainRow())
            }
        }
            .task(id: needsLargeEmotes) { await images.load(emotes.map { ChatImages.emote($0, isLarge: needsLargeEmotes) }, height: Self.emoteHeight) }
            .task(id: badges) { await images.load(badges, height: Self.badgeHeight) }
    }

    @ViewBuilder
    private var content: some View {
        let text = Text("\(name) \(message)")
        if animations.isEmpty {
            text
        } else {
            AnimatedMessage(text: text, animations: animations)
        }
    }
}

private extension ChatDetails.Role {
    var icon: String {
        switch self {
        case .broadcaster: "video.fill"
        case .moderator: "shield.fill"
        case .vip: "diamond.fill"
        case .subscriber: "star.fill"
        }
    }

    var color: Color {
        switch self {
        case .broadcaster: .red
        case .moderator: .green
        case .vip: .pink
        case .subscriber: .purple
        }
    }
}

private extension Color {
    private static let minimumBrightness = 0.45

    /// Reads a color such as `#0D4200`, and lightens dark ones so they're readable on the widget.
    init?(chatColor: String) {
        guard chatColor.count == 7, chatColor.first == "#", let value = Int(chatColor.dropFirst(), radix: 16) else { return nil }
        let red = Double(value >> 16 & 0xFF) / 255
        let green = Double(value >> 8 & 0xFF) / 255
        let blue = Double(value & 0xFF) / 255
        let brightness = 0.299 * red + 0.587 * green + 0.114 * blue
        let white = max(0, (Self.minimumBrightness - brightness) / (1 - brightness))
        self.init(red: red + (1 - red) * white, green: green + (1 - green) * white, blue: blue + (1 - blue) * white)
    }
}
