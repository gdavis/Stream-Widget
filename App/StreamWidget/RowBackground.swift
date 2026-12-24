import SwiftUI

/// Lines a row's text up with the others, without a background.
struct PlainRow: ViewModifier {
    @Environment(\.widgetScale) private var scale

    func body(content: Content) -> some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6 * scale)
            .padding(.vertical, 1.5 * scale)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Sets a row apart with a filled background and a bright crescent along its left side.
struct BorderedRow: ViewModifier {
    let edge: Color
    let fill: Color
    @Environment(\.widgetScale) private var scale

    func body(content: Content) -> some View {
        let outline = RoundedRectangle(cornerRadius: RowInterior.radius * scale, style: .circular)
        let interior = RowInterior(scale: scale)
        content
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 18 * scale)
            .padding(.vertical, 12 * scale)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                interior.fill(fill)
                // cut out, so the edge doesn't show through a see-through fill
                outline.subtracting(interior).fill(edge)
            }
    }
}

/// The part of a bordered row inside its crescent.
private struct RowInterior: Shape {
    static let radius: CGFloat = 19
    private static let edgeWidth: CGFloat = 5
    let scale: CGFloat

    func path(in rect: CGRect) -> Path {
        let inside = CGRect(x: rect.minX + Self.edgeWidth * scale, y: rect.minY, width: max(0, rect.width - Self.edgeWidth * scale), height: rect.height)
        return Path(roundedRect: inside, cornerRadius: Self.radius * scale, style: .circular)
    }
}
