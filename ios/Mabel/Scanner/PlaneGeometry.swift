import CoreGraphics

/// An endless line: every point where `normal · point == offset`.
struct Line: Sendable {
    var normal: CGVector
    var offset: CGFloat

    var direction: CGVector { CGVector(dx: -normal.dy, dy: normal.dx) }
    /// The point on the line nearest the origin; `along` is measured from here.
    var base: CGPoint { CGPoint(x: normal.dx * offset, y: normal.dy * offset) }

    init(normal: CGVector, offset: CGFloat) {
        self.normal = normal; self.offset = offset
    }

    init(through a: CGPoint, _ b: CGPoint) {
        let length = max(hypot(b.x - a.x, b.y - a.y), .ulpOfOne)
        normal = CGVector(dx: -(b.y - a.y) / length, dy: (b.x - a.x) / length)
        offset = normal.dx * a.x + normal.dy * a.y
    }

    func point(at along: CGFloat) -> CGPoint {
        CGPoint(x: base.x + direction.dx * along, y: base.y + direction.dy * along)
    }

    func along(_ point: CGPoint) -> CGFloat { point.x * direction.dx + point.y * direction.dy }

    func crossing(_ other: Line) -> CGPoint? {
        let det = normal.dx * other.normal.dy - normal.dy * other.normal.dx
        guard abs(det) > 1e-6 else { return nil }
        return CGPoint(x: (offset * other.normal.dy - other.offset * normal.dy) / det,
                       y: (normal.dx * other.offset - other.normal.dx * offset) / det)
    }
}

extension Quad {
    var area: CGFloat {
        let c = corners
        var sum: CGFloat = 0
        for i in 0..<4 { sum += c[i].x * c[(i + 1) % 4].y - c[(i + 1) % 4].x * c[i].y }
        return abs(sum) / 2
    }

    var isConvex: Bool {
        let c = corners
        var positive = 0
        for i in 0..<4 {
            let a = c[i], b = c[(i + 1) % 4], d = c[(i + 2) % 4]
            if (b.x - a.x) * (d.y - b.y) - (b.y - a.y) * (d.x - b.x) > 0 { positive += 1 }
        }
        return positive == 0 || positive == 4
    }

    func contains(_ p: CGPoint) -> Bool {
        let c = corners
        var positive = 0
        for i in 0..<4 {
            let a = c[i], b = c[(i + 1) % 4]
            if (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) >= 0 { positive += 1 }
        }
        return positive == 0 || positive == 4
    }

    /// The same shape with the corner names moved round by `steps` quarter turns.
    func turned(_ steps: Int) -> Quad {
        let c = corners
        return Quad(c[steps % 4], c[(steps + 1) % 4], c[(steps + 2) % 4], c[(steps + 3) % 4])
    }
}

/// What a quad would be if it is a flat rectangle seen through a phone's camera.
struct SeenRectangle {
    /// Width divided by height, along the quad's own top and left sides.
    var aspect: CGFloat
    /// 0 when the corners fit a true rectangle, rising to 1 as they stop doing so.
    var skew: CGFloat

    /// iPhone's main camera is a 26 mm equivalent, which is 0.75 of a 4:3 frame's long side.
    static let focalLength: CGFloat = 0.75

    init?(_ quad: Quad, in size: CGSize) {
        let focal = max(size.width, size.height) * Self.focalLength
        let c = quad.corners.map { CGPoint(x: ($0.x - size.width / 2) / focal, y: ($0.y - size.height / 2) / focal) }
        // The homography from the unit square, then its first two columns are the cover's real width and height
        // directions as the camera sees them: their lengths give the aspect, their angle the skew.
        let dx1 = c[1].x - c[2].x, dx2 = c[3].x - c[2].x, dx3 = c[0].x - c[1].x + c[2].x - c[3].x
        let dy1 = c[1].y - c[2].y, dy2 = c[3].y - c[2].y, dy3 = c[0].y - c[1].y + c[2].y - c[3].y
        let det = dx1 * dy2 - dx2 * dy1
        guard abs(det) > 1e-9 else { return nil }
        let g = (dx3 * dy2 - dx2 * dy3) / det, h = (dx1 * dy3 - dx3 * dy1) / det
        let across = (c[1].x - c[0].x + g * c[1].x, c[1].y - c[0].y + g * c[1].y, g)
        let down = (c[3].x - c[0].x + h * c[3].x, c[3].y - c[0].y + h * c[3].y, h)
        let width = (across.0 * across.0 + across.1 * across.1 + across.2 * across.2).squareRoot()
        let height = (down.0 * down.0 + down.1 * down.1 + down.2 * down.2).squareRoot()
        guard width > 1e-6, height > 1e-6 else { return nil }
        aspect = width / height
        skew = abs(across.0 * down.0 + across.1 * down.1 + across.2 * down.2) / (width * height)
    }
}
