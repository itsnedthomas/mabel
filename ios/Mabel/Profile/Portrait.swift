import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// How the profile photo sits in its circle. Zoom 1 fills it; less than 1 shows more round the face.
struct PortraitFraming: Codable, Equatable, Sendable {
    static let zooms = 0.6...3.0

    var zoom = 1.0
    /// How far the photo is moved, as a share of the circle's width.
    var x = 0.0
    var y = 0.0

    /// Keeps the photo in reach: it can't be dragged out of its circle.
    func kept(for shape: CGSize) -> PortraitFraming {
        let short = max(1, min(shape.width, shape.height))
        let zoom = min(max(zoom, Self.zooms.lowerBound), Self.zooms.upperBound)
        func limit(_ length: CGFloat) -> Double { max(0.12, abs(zoom * length / short - 1) / 2) }
        let across = limit(shape.width), down = limit(shape.height)
        return PortraitFraming(zoom: zoom, x: min(max(x, -across), across), y: min(max(y, -down), down))
    }
}

/// A photo with its edges carried outwards, so a tightly cropped one can still be shown smaller than its circle.
struct Portrait: Sendable {
    let image: UIImage
    /// The photo itself, without the added edges.
    let shape: CGSize

    private static let margin = 0.75

    init?(_ photo: UIImage) {
        guard let source = photo.cgImage else { return nil }
        let picture = CIImage(cgImage: source), short = min(picture.extent.width, picture.extent.height)
        let whole = picture.extent.insetBy(dx: -short * Self.margin, dy: -short * Self.margin).integral
        let edges = picture.clampedToExtent().applyingGaussianBlur(sigma: short * 0.04).cropped(to: whole)
        guard let drawn = CIContext().createCGImage(picture.composited(over: edges), from: whole) else { return nil }
        image = UIImage(cgImage: drawn)
        shape = picture.extent.size
    }

    /// Where the widened picture goes in a square of this side.
    func rect(_ framing: PortraitFraming, side: CGFloat) -> CGRect {
        let scale = side * framing.zoom / min(shape.width, shape.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return CGRect(x: (side - size.width) / 2 + framing.x * side, y: (side - size.height) / 2 + framing.y * side, width: size.width, height: size.height)
    }

    func framed(_ framing: PortraitFraming, side: CGFloat = 512) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in image.draw(in: rect(framing, side: side)) }
    }

    @concurrent static func make(_ photo: UIImage) async -> Portrait? { Portrait(photo) }
}
