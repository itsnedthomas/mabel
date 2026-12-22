import CoreGraphics
import CoreImage

/// Takes the tilt out of a cover, giving the flat upright picture you'd see looking straight at it.
enum CoverStraightener {
    /// Real covers sit in here; a wilder answer means the corners are a little off, not that the book is.
    static let coverShapes: ClosedRange<CGFloat> = 0.55...0.85
    private static let context = CIContext(options: [.cacheIntermediates: false])

    static func straighten(_ image: CGImage, _ quad: Quad, maxSide: CGFloat = 1400) -> CGImage? {
        let size = CGSize(width: image.width, height: image.height)
        guard quad.isConvex, quad.area > 100, let seen = SeenRectangle(quad, in: size) else { return nil }
        let aspect = min(max(seen.aspect, coverShapes.lowerBound), coverShapes.upperBound)

        func length(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
        // As tall as the cover's longest seen side, so nothing is thrown away and little is invented.
        let tall = max(length(quad.topLeft, quad.bottomLeft), length(quad.topRight, quad.bottomRight),
                       max(length(quad.topLeft, quad.topRight), length(quad.bottomLeft, quad.bottomRight)) / aspect)
        let height = min(maxSide, tall).rounded(), width = (height * aspect).rounded()
        guard width >= 1, height >= 1 else { return nil }

        // Core Image counts up from the bottom.
        func flip(_ p: CGPoint) -> CIVector { CIVector(x: p.x, y: size.height - p.y) }
        let flat = CIImage(cgImage: image).applyingFilter("CIPerspectiveCorrection", parameters: [
            "inputTopLeft": flip(quad.topLeft), "inputTopRight": flip(quad.topRight),
            "inputBottomRight": flip(quad.bottomRight), "inputBottomLeft": flip(quad.bottomLeft)
        ])
        guard !flat.extent.isEmpty, !flat.extent.isInfinite else { return nil }
        let sized = flat.transformed(by: CGAffineTransform(translationX: -flat.extent.minX, y: -flat.extent.minY)
            .concatenating(CGAffineTransform(scaleX: width / flat.extent.width, y: height / flat.extent.height)))
        return context.createCGImage(sized, from: CGRect(x: 0, y: 0, width: width, height: height),
                                     format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
    }
}
