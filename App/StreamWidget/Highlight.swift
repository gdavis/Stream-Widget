import SwiftUI

/// Sets a widget row apart with a tinted background and a bright edge.
struct Highlight: ViewModifier {
    /// Nothing leaves the row plain.
    let color: Color?
    @Environment(\.widgetScale) private var scale

    func body(content: Content) -> some View {
        content
            .padding(.vertical, color == nil ? 0 : 7 * scale)
            .padding(.horizontal, color == nil ? 0 : 10 * scale)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if let color { RoundedRectangle(cornerRadius: 6 * scale).fill(color.opacity(0.3)) }
            }
            .overlay(alignment: .leading) {
                if let color { color.frame(width: 4 * scale).clipShape(.rect(topLeadingRadius: 6 * scale, bottomLeadingRadius: 6 * scale)) }
            }
    }
}
