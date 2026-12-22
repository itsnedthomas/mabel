import CoreGraphics

/// Slides each side of a nearly right quad onto the edge beside it at full detail, then crosses the sides for the corners.
enum SideFitter {
    private static let longSide = 1200

    static func fit(_ quad: Quad, in image: CGImage) -> Quad {
        guard let map = EdgeMap(image, longSide: longSide) else { return quad }
        let rough = quad.scaled(map.scale), c = rough.corners
        let sides = (0..<4).map { fitSide(from: c[$0], to: c[($0 + 1) % 4], on: map) }
        let points = (0..<4).map { sides[($0 + 3) % 4].crossing(sides[$0]) }
        guard points.allSatisfy({ $0 != nil }) else { return quad }
        let fitted = Quad(points[0]!, points[1]!, points[2]!, points[3]!)
        // A big jump means it caught something else.
        guard fitted.isConvex, fitted.farthestCorner(from: rough) < CGFloat(longSide) * 0.012 else { return quad }
        return fitted.scaled(1 / map.scale)
    }

    private static func fitSide(from a: CGPoint, to b: CGPoint, on map: EdgeMap) -> Line {
        let line = Line(through: a, b)
        let angle = 2 * atan2(line.normal.dy, line.normal.dx), cos2 = Float(cos(angle)), sin2 = Float(sin(angle))
        let length = hypot(b.x - a.x, b.y - a.y), dx = (b.x - a.x) / length, dy = (b.y - a.y) / length
        var points: [(along: CGFloat, off: CGFloat, weight: CGFloat)] = []
        // Corners are left out: they are the part most often rounded, curled or worn.
        for along in stride(from: length * 0.04, through: length * 0.96, by: 3) {
            var best: Float = 0.3, off: CGFloat = 0
            for step in stride(from: CGFloat(-8), through: 8, by: 1) {
                let x = Int(a.x + dx * along + line.normal.dx * step), y = Int(a.y + dy * along + line.normal.dy * step)
                let support = map.support(x, y, cos2, sin2) * Float(1 - abs(step) * 0.03)
                if support > best { best = support; off = step }
            }
            if best > 0.3 { points.append((along, off, CGFloat(best))) }
        }
        guard points.count > 20 else { return line }

        var slope: CGFloat = 0, shift: CGFloat = 0
        for reach in [CGFloat(20), 4, 2.5] {
            var w: CGFloat = 0, x: CGFloat = 0, y: CGFloat = 0, xx: CGFloat = 0, xy: CGFloat = 0
            for p in points where abs(p.off - slope * p.along - shift) < reach {
                w += p.weight; x += p.weight * p.along; y += p.weight * p.off
                xx += p.weight * p.along * p.along; xy += p.weight * p.along * p.off
            }
            let spread = w * xx - x * x
            guard w > 5, spread > 1 else { return line }
            slope = (w * xy - x * y) / spread; shift = (y - slope * x) / w
        }
        func moved(_ along: CGFloat) -> CGPoint {
            let off = slope * along + shift + 0.5
            return CGPoint(x: a.x + dx * along + line.normal.dx * off, y: a.y + dy * along + line.normal.dy * off)
        }
        return Line(through: moved(0), moved(length))
    }
}
