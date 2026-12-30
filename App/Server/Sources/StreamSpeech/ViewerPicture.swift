import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Shrinks a picture to a JPEG that fits in a message to Howl.
public enum ViewerPicture {
    /// The most that Howl accepts.
    static let byteLimit = 45_000
    private static let side = 256

    /// Returns nothing for a file that isn't a picture.
    public static func prepared(from data: Data) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let opaque = opaque(picture) else { return nil }
        return [0.85, 0.6, 0.3].lazy.compactMap { jpeg(opaque, quality: $0) }.first { $0.count <= byteLimit }
    }

    /// A JPEG can't be see-through, and would be black there.
    private static func opaque(_ picture: CGImage) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        let area = CGRect(x: 0, y: 0, width: picture.width, height: picture.height)
        context.setFillColor(.white)
        context.fill(area)
        context.draw(picture, in: area)
        return context.makeImage()
    }

    private static func jpeg(_ picture: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, picture, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
