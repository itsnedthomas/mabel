import CoreGraphics

/// One possible cover, with everything the choice between them rests on.
struct ScoredQuad: Sendable {
    /// In working pixels, clockwise, starting from the corner nearest the picture's top left.
    var quad: Quad
    var sides: [Float]
    /// How much the sides run on past the corners, averaged.
    var overrun: Float
    var score: Float
}

/// Builds every sensible four-sided shape from a set of lines and scores them all the same way, wherever they came from.
struct QuadFinder {
    let map: EdgeMap
    let size: CGSize
    /// Outlines of the words in the picture, in working pixels.
    let words: [Quad]

    /// A side may run a little out of frame before the quad is dropped.
    private static let margin: CGFloat = 0.01
    static let smallestArea: CGFloat = 0.06

    init(map: EdgeMap, words: [Quad]) {
        self.map = map; self.words = words
        size = CGSize(width: map.width, height: map.height)
    }

    func best(from lines: [EdgeLine], keep: Int) -> [ScoredQuad] {
        let count = lines.count
        guard count >= 4 else { return [] }
        let slack = max(size.width, size.height) * Self.margin
        let frame = CGRect(origin: .zero, size: size).insetBy(dx: -slack, dy: -slack)
        let shortest = min(size.width, size.height) * 0.2

        // Where each pair of lines meet, measured along each of them.
        var along = [CGFloat](repeating: .nan, count: count * count)
        for i in 0..<count {
            for j in i + 1..<count {
                let turn = abs(lines[i].line.normal.dx * lines[j].line.normal.dx + lines[i].line.normal.dy * lines[j].line.normal.dy)
                guard turn < 0.75, let point = lines[i].line.crossing(lines[j].line), frame.contains(point) else { continue }
                along[i * count + j] = lines[i].line.along(point)
                along[j * count + i] = lines[j].line.along(point)
            }
        }

        var found: [(Float, Int, Int, Int, Int)] = []
        var rungs: [(line: Int, atI: CGFloat, atJ: CGFloat, cover: Float)] = []
        for i in 0..<count {
            for j in i + 1..<count {
                let turn = abs(lines[i].line.normal.dx * lines[j].line.normal.dx + lines[i].line.normal.dy * lines[j].line.normal.dy)
                if turn < 0.75 { continue }
                rungs.removeAll(keepingCapacity: true)
                for k in 0..<count {
                    let atI = along[i * count + k], atJ = along[j * count + k]
                    if atI.isNaN || atJ.isNaN { continue }
                    let a = along[k * count + i], b = along[k * count + j]
                    if abs(a - b) < shortest { continue }
                    let cover = lines[k].coverage(from: a, to: b)
                    if cover > 0.12 { rungs.append((k, atI, atJ, cover)) }
                }
                guard rungs.count > 1 else { continue }
                for a in 0..<rungs.count - 1 {
                    for b in a + 1..<rungs.count {
                        let k = rungs[a], l = rungs[b]
                        if abs(k.atI - l.atI) < shortest || abs(k.atJ - l.atJ) < shortest { continue }
                        let first = lines[i].coverage(from: k.atI, to: l.atI)
                        if first < 0.12 { continue }
                        let second = lines[j].coverage(from: k.atJ, to: l.atJ)
                        if second < 0.12 { continue }
                        // Each opposite pair is met twice, once from each side; keep one.
                        if min(i, j) > min(k.line, l.line) { continue }
                        let rough = Self.edgeScore([first, second, k.cover, l.cover])
                        if rough > 0.35 { found.append((rough, i, j, k.line, l.line)) }
                    }
                }
            }
        }
        found.sort { $0.0 > $1.0 }

        let scored = found.prefix(4000).compactMap { score(lines[$0.1], lines[$0.3], lines[$0.2], lines[$0.4]) }
        return Self.distinct(scored, keep: keep, apart: max(size.width, size.height) * 0.02)
    }

    /// Scores the shape these four lines enclose, taken in order round it.
    func score(_ a: EdgeLine, _ b: EdgeLine, _ c: EdgeLine, _ d: EdgeLine) -> ScoredQuad? {
        guard let ab = a.line.crossing(b.line), let bc = b.line.crossing(c.line),
              let cd = c.line.crossing(d.line), let da = d.line.crossing(a.line) else { return nil }
        let quad = Quad(da, ab, bc, cd)
        let share = quad.area / (size.width * size.height)
        guard quad.isConvex, share > Self.smallestArea, let seen = SeenRectangle(quad, in: size) else { return nil }
        let shape = Self.shapeScore(seen)
        guard shape > 0.05 else { return nil }
        var sides: [Float] = [], overrun: Float = 0
        for (side, from, to) in [(a, da, ab), (b, ab, bc), (c, bc, cd), (d, cd, da)] {
            let start = side.line.along(from), end = side.line.along(to)
            sides.append(side.coverage(from: start, to: end))
            overrun += (side.overrun(from: start, past: end) + side.overrun(from: end, past: start)) / 8
        }
        let score = Self.edgeScore(sides) * (1 - 0.35 * overrun) * shape * wordScore(quad) * readingScore(quad, aspect: seen.aspect) * Float(pow(min(share, 0.6) / 0.6, 0.12))
        return ScoredQuad(quad: quad, sides: sides, overrun: overrun, score: score)
    }

    /// One faint side is common (pale cover, pale desk), so it costs, but does not rule the quad out.
    static func edgeScore(_ sides: [Float]) -> Float {
        let sorted = sides.sorted()
        return 0.4 * (sorted[0] + 0.15) / 1.15 + 0.6 * (sorted[1] * sorted[2] * sorted[3])
    }

    /// Four lines picked at random rarely make something that could be a real rectangle, let alone a book.
    static func shapeScore(_ seen: SeenRectangle) -> Float {
        let aspect = seen.aspect > 1 ? 1 / seen.aspect : seen.aspect
        let outside = max(0, 0.6 - aspect, aspect - 0.78)
        return Float(exp(-pow(outside / 0.09, 2)) * exp(-pow(max(0, seen.skew - 0.02) / 0.09, 2)))
    }

    /// Words belong wholly on the cover or wholly off it. A side that cuts through them is not the cover's side.
    private func wordScore(_ quad: Quad) -> Float {
        var inside: CGFloat = 0, cut: CGFloat = 0, all: CGFloat = 0
        for word in words {
            var hits: CGFloat = 0
            for step in 0...8 {
                let t = 0.04 + CGFloat(step) * 0.115
                let top = CGPoint(x: word.topLeft.x + (word.topRight.x - word.topLeft.x) * t, y: word.topLeft.y + (word.topRight.y - word.topLeft.y) * t)
                let low = CGPoint(x: word.bottomLeft.x + (word.bottomRight.x - word.bottomLeft.x) * t, y: word.bottomLeft.y + (word.bottomRight.y - word.bottomLeft.y) * t)
                let up = CGPoint(x: top.x * 0.75 + low.x * 0.25, y: top.y * 0.75 + low.y * 0.25)
                let down = CGPoint(x: top.x * 0.25 + low.x * 0.75, y: top.y * 0.25 + low.y * 0.75)
                if quad.contains(up) { hits += 1 }
                if quad.contains(down) { hits += 1 }
            }
            let share = hits / 18, area = word.area
            all += area
            inside += area * share
            if share > 0.08, share < 0.92 { cut += area }
        }
        guard all > 0 else { return 0.8 }
        return Float((0.6 + 0.4 * inside / all) * (1 - 0.6 * min(1, cut / max(inside, 1))))
    }

    /// Lettering runs parallel to a cover's top, so on the right quad it heads for the same vanishing point, and the
    /// cover is taller than it is wide measured that way. Stray or curved words only cost their own share.
    private func readingScore(_ quad: Quad, aspect: CGFloat) -> Float {
        let c = quad.corners
        let level = [Line(through: c[0], c[1]), Line(through: c[3], c[2])], upright = [Line(through: c[0], c[3]), Line(through: c[1], c[2])]
        func heading(_ pair: [Line], at p: CGPoint) -> CGVector {
            guard let far = pair[0].crossing(pair[1]) else { return pair[0].direction }
            let length = max(hypot(far.x - p.x, far.y - p.y), 1)
            return CGVector(dx: (far.x - p.x) / length, dy: (far.y - p.y) / length)
        }
        var good: CGFloat = 0, all: CGFloat = 0
        for word in words {
            let middle = word.centre
            guard quad.contains(middle) else { continue }
            let run = CGVector(dx: word.topRight.x + word.bottomRight.x - word.topLeft.x - word.bottomLeft.x,
                               dy: word.topRight.y + word.bottomRight.y - word.topLeft.y - word.bottomLeft.y)
            let length = hypot(run.dx, run.dy)
            guard length > 0 else { continue }
            func offAngle(_ d: CGVector) -> CGFloat { asin(min(1, abs(run.dx * d.dy - run.dy * d.dx) / length)) * 180 / .pi }
            let across = offAngle(heading(level, at: middle)), down = offAngle(heading(upright, at: middle))
            let off = aspect < 1 ? across : down
            all += length
            good += length * exp(-pow(max(0, off - 2) / 5, 2))
        }
        return all > 0 ? Float(0.45 + 0.55 * good / all) : 1
    }

    static func distinct(_ quads: [ScoredQuad], keep: Int, apart: CGFloat) -> [ScoredQuad] {
        var kept: [ScoredQuad] = []
        for one in quads.sorted(by: { $0.score > $1.score }) where kept.count < keep {
            let turned = one.quad.uprightish
            if kept.contains(where: { $0.quad.farthestCorner(from: turned) < apart }) { continue }
            kept.append(ScoredQuad(quad: turned, sides: one.sides, overrun: one.overrun, score: one.score))
        }
        return kept
    }
}

extension Quad {
    func farthestCorner(from other: Quad) -> CGFloat {
        zip(corners, other.corners).map { hypot($0.x - $1.x, $0.y - $1.y) }.max()!
    }

    /// Clockwise on screen, named so the top edge is the one nearest the top of the picture.
    var uprightish: Quad {
        let c = corners
        let middle = CGPoint(x: c.map(\.x).reduce(0, +) / 4, y: c.map(\.y).reduce(0, +) / 4)
        let turning = (c[1].x - c[0].x) * (c[2].y - c[1].y) - (c[1].y - c[0].y) * (c[2].x - c[1].x)
        let clockwise = turning > 0 ? self : Quad(c[0], c[3], c[2], c[1])
        // The top edge's outward direction should point up as nearly as possible.
        let best = (0..<4).min { a, b in
            func height(_ steps: Int) -> CGFloat {
                let q = clockwise.turned(steps)
                let mid = CGPoint(x: (q.topLeft.x + q.topRight.x) / 2 - middle.x, y: (q.topLeft.y + q.topRight.y) / 2 - middle.y)
                return mid.y / max(hypot(mid.x, mid.y), 1)
            }
            return height(a) < height(b)
        }!
        return clockwise.turned(best)
    }
}
