import StreamEvents
import SwiftUI

/// Where everything goes on the widget's artwork, in points at its full size.
enum WidgetLayout {
    static let canvas = CGSize(width: 1725, height: 448)
    /// Its right edge is under the message panel, and the widget cuts off its bottom 5 points.
    static let backdrop = CGRect(x: 2, y: 21, width: 582, height: 432)
    /// Fits the built-in artwork's rounded corner.
    static let backdropRadius: CGFloat = 24
    static let panel = CGRect(x: 569, y: 24, width: 1152, height: 424)
    static let panelRadius: CGFloat = 16
    /// The capsule sits across the panel's top edge, above the line between the columns.
    static let capsuleCenter = CGPoint(x: 1149, y: 23)
    static let capsuleMaxWidth: CGFloat = 1000

    static func column(for category: StreamEvent.Category) -> CGRect {
        switch category {
        case .project: CGRect(x: 581, y: 57, width: 551, height: 379)
        case .community: CGRect(x: 1162, y: 57, width: 552, height: 379)
        }
    }
}

extension View {
    /// Puts a view in an area of the artwork, inside a stack aligned to its top left corner.
    func placed(in area: CGRect, scale: CGFloat, alignment: Alignment = .topLeading) -> some View {
        frame(width: area.width * scale, height: area.height * scale, alignment: alignment)
            .offset(x: area.minX * scale, y: area.minY * scale)
    }
}
