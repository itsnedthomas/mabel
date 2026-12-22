import CoreGraphics

/// Four corners, clockwise from the cover's own top left. Coordinates are in whatever space the maker says:
/// the scanner uses upright image pixels with the origin at the top left.
struct Quad: Equatable, Sendable {
    var topLeft: CGPoint
    var topRight: CGPoint
    var bottomRight: CGPoint
    var bottomLeft: CGPoint

    var corners: [CGPoint] { [topLeft, topRight, bottomRight, bottomLeft] }

    init(_ topLeft: CGPoint, _ topRight: CGPoint, _ bottomRight: CGPoint, _ bottomLeft: CGPoint) {
        self.topLeft = topLeft; self.topRight = topRight; self.bottomRight = bottomRight; self.bottomLeft = bottomLeft
    }

    init(rect: CGRect) {
        self.init(CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
                  CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY))
    }

    func map(_ change: (CGPoint) -> CGPoint) -> Quad {
        Quad(change(topLeft), change(topRight), change(bottomRight), change(bottomLeft))
    }

    /// A straight-line blend of each corner. At 0 this quad, at 1 the other.
    func blended(to other: Quad, _ t: CGFloat) -> Quad {
        func mix(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
        return Quad(mix(topLeft, other.topLeft), mix(topRight, other.topRight),
                    mix(bottomRight, other.bottomRight), mix(bottomLeft, other.bottomLeft))
    }
}
