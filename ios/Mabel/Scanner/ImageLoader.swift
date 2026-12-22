import CoreGraphics
import Foundation
import ImageIO

/// Turns picked photo data (HEIC, JPEG, any EXIF orientation) into an upright image.
enum ImageLoader {
    static let maxSide = 2400

    static func upright(_ data: Data, maxSide: Int = maxSide) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        // ImageIO's thumbnailer turns and shrinks while decoding, so a 48 MP photo never sits in memory at full size.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
