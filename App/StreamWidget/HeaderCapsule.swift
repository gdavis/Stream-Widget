import StreamEvents
import SwiftUI

/// What the capsule at the top of the widget can show.
enum HeaderContent: Hashable {
    case supporter(TopSupporter)
    case promo(PromoLine)
}

extension View {
    /// The dark, outlined look of everything that sits on top of the message panel.
    func capsuleBackground(width: CGFloat? = nil) -> some View {
        background {
            Capsule()
                .fill(Color(hex: 0x090A11))
                .strokeBorder(Color(hex: 0x805535))
                .frame(width: width)
                .shadow(color: .black.opacity(0.25), radius: 4, y: 4)
        }
    }
}

/// Shows one thing at a time. To change it, the text fades out, the capsule resizes to fit what's next, and the new text fades in.
struct HeaderCapsule: View {
    private static let fadeDuration = 0.25
    private static let resizeDuration = 0.35
    /// How long it takes until new text is readable.
    static let changeDuration = Duration.seconds(fadeDuration * 2 + resizeDuration)
    let content: HeaderContent?
    @State private var shown: HeaderContent?
    @State private var isTextVisible = true
    @State private var width: CGFloat?

    var body: some View {
        ZStack {
            if let shown {
                ZStack {
                    // keeps the capsule's height when a long line shrinks
                    Text(verbatim: " ").hidden()
                    HeaderCapsuleText(content: shown)
                        .opacity(isTextVisible ? 1 : 0)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6.5)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { newWidth in
                    withAnimation(isTextVisible ? nil : .easeInOut(duration: Self.resizeDuration)) { width = newWidth }
                }
                .capsuleBackground(width: width)
                .transition(.opacity)
            }
        }
        .task(id: content) { await change() }
    }

    private func change() async {
        let fade = Animation.easeInOut(duration: Self.fadeDuration)
        guard let content, let shown else {
            isTextVisible = true
            return withAnimation(fade) { self.shown = content }
        }
        if content != shown {
            withAnimation(fade) { isTextVisible = false }
            guard (try? await Task.sleep(for: .seconds(Self.fadeDuration))) != nil else { return }
            self.shown = content
            guard (try? await Task.sleep(for: .seconds(Self.resizeDuration))) != nil else { return }
        }
        withAnimation(fade) { isTextVisible = true }
    }
}

private struct HeaderCapsuleText: View {
    private static let label = Color(hex: 0x8186DC)
    private static let amount = Color(hex: 0xE5E200)
    let content: HeaderContent

    private var text: Text {
        switch content {
        case .supporter(let supporter):
            Text("\(Text(supporter.title.label.uppercased() + ":").foregroundStyle(Self.label)) \(supporter.name)\(total(for: supporter))").bold()
        case .promo(let line):
            line.label
        }
    }

    var body: some View {
        text
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private func total(for supporter: TopSupporter) -> Text {
        if let count = supporter.giftCount {
            return Text(" x\(count)").foregroundStyle(Self.amount)
        }
        if let cents = supporter.donatedCents {
            return Text(" \((Decimal(cents) / 100).formatted(.currency(code: "USD")))").foregroundStyle(Self.amount)
        }
        return Text("")
    }
}
