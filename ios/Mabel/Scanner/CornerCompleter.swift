import CoreGraphics
import simd

/// For a cover that melts into the desk on two sides. Two clear sides meeting at a corner, plus the knowledge that the
/// cover is a rectangle seen by a phone's camera, leave few places for the other two, so faint traces are enough there.
struct CornerCompleter {
    let finder: QuadFinder
    private var map: EdgeMap { finder.map }

    func best(from lines: [EdgeLine]) -> ScoredQuad? {
        clearCorners(in: lines).flatMap { corner in
            let found = complete(corner).sorted { $0.score > $1.score }
            let apart = max(finder.size.width, finder.size.height) * 0.02
            return QuadFinder.distinct(found.map(\.shape), keep: 3, apart: apart).compactMap { one in
                found.first { $0.score == one.score }.map { settle($0, corner: corner) }
            }
        }.max { $0.score < $1.score }
    }

    /// The search steps are coarse, so nudge the ends of the two faint sides while that improves the score.
    private func settle(_ start: Found, corner: Corner) -> ScoredQuad {
        var best = start.shape
        var points = [start.shape.quad.topRight, start.shape.quad.bottomRight, start.shape.quad.bottomLeft]
        for step in [CGFloat(4), 2, 1] {
            var improved = true
            while improved {
                improved = false
                for i in points.indices {
                    for (dx, dy) in [(step, 0), (-step, 0), (0, step), (0, -step)] {
                        var moved = points
                        moved[i].x += dx; moved[i].y += dy
                        let across = EdgeLine(Line(through: moved[0], moved[1]), on: map), down = EdgeLine(Line(through: moved[1], moved[2]), on: map)
                        guard let next = finder.score(corner.a, across, down, corner.b), next.score > best.score + 0.001 else { continue }
                        best = next; improved = true
                        points = [next.quad.topRight, next.quad.bottomRight, next.quad.bottomLeft]
                    }
                }
            }
        }
        return best
    }

    private struct Found {
        /// Corners run: the clear corner, the end of side A, the far corner, the end of side B.
        var shape: ScoredQuad
        var score: Float { shape.score }
    }

    private struct Corner {
        var a: EdgeLine, b: EdgeLine
        var point: CGPoint
        /// Which way along each line the cover lies, and how far the clear edge reaches.
        var reachA: CGFloat, reachB: CGFloat
        var strength: CGFloat { min(abs(reachA), abs(reachB)) }
    }

    private func clearCorners(in lines: [EdgeLine]) -> [Corner] {
        let clear = lines.prefix(24)
        let least = min(finder.size.width, finder.size.height) * 0.3
        let frame = CGRect(origin: .zero, size: finder.size)
        var corners: [Corner] = []
        for (i, a) in clear.enumerated() {
            for b in clear.dropFirst(i + 1) {
                let turn = abs(a.line.normal.dx * b.line.normal.dx + a.line.normal.dy * b.line.normal.dy)
                guard turn < 0.6, let point = a.line.crossing(b.line), frame.contains(point) else { continue }
                for signA in [CGFloat(1), -1] {
                    let reachA = a.clearReach(from: a.line.along(point), towards: signA)
                    guard abs(reachA) > least else { continue }
                    for signB in [CGFloat(1), -1] {
                        let reachB = b.clearReach(from: b.line.along(point), towards: signB)
                        if abs(reachB) > least { corners.append(Corner(a: a, b: b, point: point, reachA: reachA, reachB: reachB)) }
                    }
                }
            }
        }
        return Array(corners.sorted { $0.strength > $1.strength }.prefix(6))
    }

    private func complete(_ corner: Corner) -> [Found] {
        let focal = max(finder.size.width, finder.size.height) * SeenRectangle.focalLength
        let middle = CGPoint(x: finder.size.width / 2, y: finder.size.height / 2)
        func ray(_ p: CGPoint) -> SIMD3<Double> { SIMD3((p.x - middle.x) / focal, (p.y - middle.y) / focal, 1) }
        // A line in the picture is a plane through the eye; the side's real direction lies in that plane.
        func plane(_ line: Line) -> SIMD3<Double> { simd_normalize(simd_cross(ray(line.point(at: 0)), ray(line.point(at: 100)))) }
        let planeA = plane(corner.a.line), planeB = plane(corner.b.line)
        let flat = simd_normalize(SIMD3(-planeA.y, planeA.x, 0)), deep = simd_cross(planeA, flat)
        let origin = ray(corner.point)

        /// How far along a real direction the cover reaches when its end is seen at `p`, in units of the corner's depth.
        func length(_ p: CGPoint, _ direction: SIMD3<Double>) -> Double {
            let r = ray(p), normal = simd_cross(r, simd_cross(origin, direction))
            let below = simd_dot(direction, normal)
            return abs(below) > 1e-9 ? abs(simd_dot(origin, normal) / below) : 0
        }
        /// The picture of a line through `p` running in a real direction.
        func seenLine(from p: CGPoint, _ direction: SIMD3<Double>) -> Line {
            let r = ray(p)
            return Line(through: p, CGPoint(x: p.x + (direction.x - direction.z * r.x) * 400, y: p.y + (direction.y - direction.z * r.y) * 400))
        }
        /// Where the far end of a side might be: anywhere the clear edge still runs.
        func ends(_ line: EdgeLine, _ reach: CGFloat) -> [CGPoint] {
            let start = line.line.along(corner.point), sign: CGFloat = reach > 0 ? 1 : -1
            return stride(from: abs(reach) * 0.4, through: abs(reach) * 1.06, by: 2.5).map { line.line.point(at: start + sign * $0) }
        }
        let endsA = ends(corner.a, corner.reachA), endsB = ends(corner.b, corner.reachB)

        var best: [(Float, EdgeLine, EdgeLine)] = []
        for degrees in stride(from: -57.0, through: 57, by: 3) {
            let angle = degrees * .pi / 180
            let directionA = flat * cos(angle) + deep * sin(angle)
            let directionB = simd_normalize(simd_cross(planeB, directionA))
            // A cover tilted further than this from the camera can't be read anyway.
            guard abs(simd_cross(directionA, directionB).z) > 0.5 else { continue }
            let farA = endsA.map { (line: EdgeLine(seenLine(from: $0, directionB), on: map), end: $0, length: length($0, directionA)) }
            let farB = endsB.map { (line: EdgeLine(seenLine(from: $0, directionA), on: map), end: $0, length: length($0, directionB)) }
            for a in farA {
                for b in farB {
                    let ratio = min(a.length, b.length) / max(a.length, b.length, 1e-9)
                    if ratio < 0.56 || ratio > 0.82 { continue }
                    let lineA = a.line.line, lineB = b.line.line
                    guard let last = lineA.crossing(lineB) else { continue }
                    let coverA = a.line.coverage(from: lineA.along(a.end), to: lineA.along(last))
                    let coverB = b.line.coverage(from: lineB.along(b.end), to: lineB.along(last))
                    if min(coverA, coverB) < 0.2 || coverA + coverB < 0.6 { continue }
                    best.append((coverA + coverB, a.line, b.line))
                }
            }
        }
        best.sort { $0.0 > $1.0 }
        return best.prefix(1500).compactMap { finder.score(corner.a, $0.1, $0.2, corner.b).map(Found.init) }
    }
}
