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

    func body(content: Content) -> some View {
        content
            .padding(.vertical, color == nil ? 0 : 7 * scale)
            .padding(.horizontal, color == nil ? 0 : 10 * scale)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if let color {
                    let shape = RoundedRectangle(cornerRadius: 6 * scale)
                    if let pulsesTo {
                        KeyframeAnimator(initialValue: fill, repeating: true) { opacity in
                            shape.fill(color.opacity(opacity))
                        } keyframes: { _ in
                            LinearKeyframe(pulsesTo, duration: 1.6, timingCurve: .easeInOut)
                            LinearKeyframe(fill, duration: 1.6, timingCurve: .easeInOut)
                        }
                    } else {
                        shape.fill(color.opacity(fill))
                    }
                }
            }
            .overlay(alignment: .leading) {
                if let color {
                    color.opacity(edge)
                        .frame(width: edgeWidth * scale)
                        .clipShape(.rect(topLeadingRadius: 6 * scale, bottomLeadingRadius: 6 * scale))
                }
            }
    }
}
