import CoreGraphics
import Foundation

/// A line through the picture with how well each stretch of it sits on a real edge.
struct EdgeLine: Sendable {
    let line: Line
    /// `total[i]` is the summed support from the line's start up to step i, so any stretch is one subtraction.
    private let total: [Float]
    private let start: CGFloat

    init(_ line: Line, on map: EdgeMap) {
        self.line = line
        let angle = 2 * atan2(line.normal.dy, line.normal.dx)
        let cos2 = Float(cos(angle)), sin2 = Float(sin(angle))
        let corners = [CGPoint.zero, CGPoint(x: map.width, y: 0), CGPoint(x: 0, y: map.height), CGPoint(x: map.width, y: map.height)]
        let reach = corners.map(line.along)
        let start = reach.min()!, end = reach.max()!
        let (nx, ny) = (line.normal.dx, line.normal.dy), (dx, dy) = (line.direction.dx, line.direction.dy)
        var x = line.base.x + dx * start, y = line.base.y + dy * start
        var sum: Float = 0
        var total: [Float] = [0]
        total.reserveCapacity(Int(end - start) + 2)
        for _ in 0...Int(end - start) {
            // Covers curl and lenses bend, so an edge may wander a pixel or so off the straight line.
            var best: Float = 0
            if x > -3, y > -3, x < CGFloat(map.width) + 3, y < CGFloat(map.height) + 3 {
                for step in -1...1 {
                    let off = CGFloat(step) * 1.2
                    best = max(best, map.support(Int(x + nx * off), Int(y + ny * off), cos2, sin2))
                }
            }
            sum += min(1, max(0, best - 0.25) * 2)
            total.append(sum)
            x += dx; y += dy
        }
        self.total = total; self.start = start
    }

    /// The share of the stretch between two points that sits on an edge, 0 to 1.
    @inline(__always)
    func coverage(from a: CGFloat, to b: CGFloat) -> Float {
        let last = total.count - 1
        let i = min(last, max(0, Int(min(a, b) - start))), j = min(last, max(0, Int(max(a, b) - start)))
        return j > i ? (total[j] - total[i]) / Float(j - i) : 0
    }

    /// How far the edge carries on past a corner, as a share of the first tenth of a side beyond it. A cover's side
    /// stops at its corner; a desk edge, a printed band or the spine's crease runs on.
    @inline(__always)
    func overrun(from inner: CGFloat, past corner: CGFloat) -> Float {
        let stretch = (corner - inner) * 0.1, gap: CGFloat = corner > inner ? 4 : -4
        return coverage(from: corner + gap, to: corner + gap + stretch)
    }

    /// Signed distance the edge runs unbroken from a point, letting small gaps pass.
    func clearReach(from point: CGFloat, towards sign: CGFloat) -> CGFloat {
        let step: CGFloat = 12
        var at = point, gap: CGFloat = 0, reach: CGFloat = 0
        while gap <= 2 * step, at - start > -step, at - start < CGFloat(total.count) + step {
            let next = at + sign * step
            if coverage(from: at, to: next) > 0.5 { gap = 0; reach = next - point } else { gap += step }
            at = next
        }
        return reach
    }

    /// The most support in any one stretch, less what a line through clutter would pick up by chance.
    var longestRun: Float {
        var best: Float = 0, low = Float.infinity
        for (i, sum) in total.enumerated() {
            let ahead = sum - 0.45 * Float(i)
            low = min(low, ahead)
            best = max(best, ahead - low)
        }
        return best
    }
}

/// Finds the long straight edges in an edge map with a Hough vote.
enum LineFinder {
    private static let angles = 180

    static func lines(in map: EdgeMap, limit: Int) -> [EdgeLine] {
        let (width, height) = (map.width, map.height)
        let reach = Int(hypot(Double(width), Double(height))) + 4
        let columns = 2 * reach
        var votes = [Float](repeating: 0, count: columns * angles)
        let cosines = (0..<angles).map { cosf(Float($0) * .pi / Float(angles)) }
        let sines = (0..<angles).map { sinf(Float($0) * .pi / Float(angles)) }
        var edges: [(x: Float, y: Float, cos2: Float, sin2: Float)] = []
        edges.reserveCapacity(width * height / 10)

        map.across.withUnsafeBufferPointer { across in
            map.slant.withUnsafeBufferPointer { slant in
                map.energy.withUnsafeBufferPointer { energy in
                    votes.withUnsafeMutableBufferPointer { votes in
                        for y in 2..<height - 2 {
                            for x in 2..<width - 2 {
                                let i = y * width + x
                                let a = across[i], s = slant[i]
                                let strength = a * a + s * s
                                if strength < 0.12 { continue }
                                // Keep only the crest of each edge: compare with the neighbours across it.
                                let e = energy[i]
                                let angle = atan2f(s, a) / 2
                                let nx = cosf(angle), ny = sinf(angle)
                                let step = (abs(ny) > 0.38 ? (ny > 0 ? width : -width) : 0) + (abs(nx) > 0.38 ? (nx > 0 ? 1 : -1) : 0)
                                if e < energy[i + step] || e < energy[i - step] { continue }
                                let weight = strength.squareRoot()
                                edges.append((Float(x), Float(y), a / weight, s / weight))
                                let middle = Int((angle * Float(angles) / .pi).rounded())
                                for offset in -4...4 {
                                    let t = (middle + offset + 2 * angles) % angles
                                    let rho = Float(x) * cosines[t] + Float(y) * sines[t]
                                    let bin = Int(rho + Float(reach))
                                    votes[t * columns + bin] += weight * (offset.magnitude > 2 ? 0.5 : 1)
                                }
                            }
                        }
                    }
                }
            }
        }

        // Peaks, strongest first, each clearing the bins around it so one edge gives one line.
        var peaks: [(Float, Int, Int)] = []
        votes.withUnsafeBufferPointer { votes in
            let least = Float(max(width, height)) * 0.06
            for t in 0..<angles {
                for r in 2..<columns - 2 {
                    let i = t * columns + r
                    let sum = votes[i - 1] + votes[i] + votes[i + 1]
                    if votes[i] >= votes[i - 1], votes[i] > votes[i + 1], sum > least { peaks.append((sum, t, r)) }
                }
            }
        }
        peaks.sort { $0.0 > $1.0 }
        var chosen: [(Int, Int)] = []
        for (_, t, r) in peaks where chosen.count < limit * 3 {
            let taken = chosen.contains { other in
                var turn = abs(other.0 - t), shift = abs(other.1 - r)
                if turn > angles / 2 { turn = angles - turn; shift = abs((columns - other.1) - r) }
                return turn <= 4 && shift <= 5
            }
            if !taken { chosen.append((t, r)) }
        }
        // Votes favour short bold strokes such as lettering; a cover's side is one long run, so rank again by that.
        let settled = chosen.map { t, r in
            let line = Line(normal: CGVector(dx: CGFloat(cosines[t]), dy: CGFloat(sines[t])), offset: CGFloat(r - reach) + 0.5)
            let found = EdgeLine(settle(line, on: edges), on: map)
            return (found, found.longestRun)
        }
        return settled.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0)
    }

    /// Slides a voted line onto the edge pixels beside it by least squares.
    private static func settle(_ line: Line, on edges: [(x: Float, y: Float, cos2: Float, sin2: Float)]) -> Line {
        var line = line
        for reach in [Float(3), 2] {
            let nx = Float(line.normal.dx), ny = Float(line.normal.dy), offset = Float(line.offset)
            let cos2 = nx * nx - ny * ny, sin2 = 2 * nx * ny
            var n: Float = 0, sx: Float = 0, sy: Float = 0, sxx: Float = 0, syy: Float = 0, sxy: Float = 0
            for p in edges where abs(p.x * nx + p.y * ny - offset) < reach && p.cos2 * cos2 + p.sin2 * sin2 > 0.85 {
                n += 1; sx += p.x; sy += p.y; sxx += p.x * p.x; syy += p.y * p.y; sxy += p.x * p.y
            }
            guard n > 12 else { return line }
            let mx = sx / n, my = sy / n
            let vxx = sxx / n - mx * mx, vyy = syy / n - my * my, vxy = sxy / n - mx * my
            let along = atan2f(2 * vxy, vxx - vyy) / 2
            let normal = CGVector(dx: CGFloat(-sinf(along)), dy: CGFloat(cosf(along)))
            line = Line(normal: normal, offset: normal.dx * CGFloat(mx) + normal.dy * CGFloat(my))
        }
        return line
    }
}
