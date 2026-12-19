import StreamEvents
import SwiftUI

struct ChatRow: View {
    private static let colors: [Color] = [.pink, .orange, .yellow, .green, .mint, .cyan, .blue, .purple]
    let entry: StreamEvent
    @Environment(EmoteImages.self) private var emotes

    private var color: Color {
        if let chosen = entry.chat?.color.flatMap(Color.init(chatColor:)) { return chosen }
        let total = entry.sender.unicodeScalars.reduce(UInt32(0)) { $0 &+ $1.value }
        return Self.colors[Int(total) % Self.colors.count]
    }

    private var name: Text {
        let name = Text(entry.sender).bold().foregroundStyle(color)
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
                guard let image = emotes.images[id] else { return Text("\(text)\(name)") }
                return Text("\(text)\(Text(Image(nsImage: image)).baselineOffset(-5).accessibilityLabel(name))")
            }
        }
    }

    var body: some View {
        Text("\(name) \(message)")
            .fixedSize(horizontal: false, vertical: true)
            .task { await emotes.load(entry.chat?.emotes ?? []) }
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
