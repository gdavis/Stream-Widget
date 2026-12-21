import SwiftUI

/// Sets a widget row apart with a tinted background and a bright edge.
struct Highlight: ViewModifier {
    /// Nothing leaves the row plain.
    let color: Color?
    var fill = 0.3
    /// When set, the fill slowly breathes between `fill` and this opacity.
    var pulsesTo: Double?
    var edge = 1.0
    var edgeWidth: CGFloat = 4
    @Environment(\.widgetScale) private var scale
    @State private var isBright = false

    private var fillOpacity: Double { isBright ? pulsesTo ?? fill : fill }

    func body(content: Content) -> some View {
        content
            .padding(.vertical, color == nil ? 0 : 7 * scale)
            .padding(.horizontal, color == nil ? 0 : 10 * scale)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if let color { RoundedRectangle(cornerRadius: 6 * scale).fill(color.opacity(fillOpacity)) }
            }
            .overlay(alignment: .leading) {
                if let color {
                    color.opacity(edge)
                        .frame(width: edgeWidth * scale)
                        .clipShape(.rect(topLeadingRadius: 6 * scale, bottomLeadingRadius: 6 * scale))
                }
            }
            .onChange(of: pulsesTo != nil, initial: true) { _, pulses in
                if pulses {
                    withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { isBright = true }
                } else {
                    withAnimation(.default) { isBright = false }
                }
            }
    }
}
