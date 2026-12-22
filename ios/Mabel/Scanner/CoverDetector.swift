import CoreGraphics
import Vision

/// A book cover found in a picture.
struct DetectedCover: Equatable, Sendable {
    /// In the picture's upright pixels, origin top left, clockwise from the cover's own top left.
    var quad: Quad
    /// How sure we are, 0 to 1.
    var confidence: Double
    var hasText: Bool
}

/// Finds a book cover's four corners.
///
/// Several finders suggest lines: our own edge search and Vision's rectangle and document finders. None is believed on
/// its own word (Vision's document finder reports 97% for nonsense in the simulator). Every shape the lines can make is
/// scored the same way: do its sides sit on real edges, could it be a flat book seen by a phone, and do words lie on it.
enum CoverDetector {
    /// Below this score nothing is returned: no outline is better than a wrong one.
    static let leastScore: Float = 0.42
    /// The score that counts as certain.
    static let fullScore: Float = 0.7
    /// Under this, it's worth the slower search for a cover with two faint sides.
    private static let clearScore: Float = 0.5
    private static let stillSide = 640
    private static let liveSide = 480

    @concurrent
    static func detect(in image: CGImage) async -> DetectedCover? {
        guard let map = EdgeMap(image, longSide: stillSide) else { return nil }
        let words = WordFinder.words(in: image, fast: false)
        guard let best = search(image, map: map, words: words), best.score >= leastScore else { return nil }
        let quad = SideFitter.fit(best.quad.scaled(1 / map.scale), in: image)
        return DetectedCover(quad: turnUpright(quad, words: words, in: image), confidence: confidence(best.score), hasText: words.areOn(quad))
    }

    /// The best-scoring shape, however poor.
    static func search(_ image: CGImage, map: EdgeMap, words: WordFinder.Words) -> ScoredQuad? {
        let lines = LineFinder.lines(in: map, limit: 80) + visionLines(in: image, on: map)
        let finder = QuadFinder(map: map, words: words.outlines.map { $0.scaled(map.scale) })
        let best = finder.best(from: lines, keep: 1).first
        if let best, best.score >= clearScore { return best }
        let completed = CornerCompleter(finder: finder).best(from: lines)
        return [best, completed].compactMap(\.self).max { $0.score < $1.score }
    }

    /// The quick version for live frames: smaller, no Vision outlines, and words are only looked for on a likely cover.
    static func detectLive(in image: CGImage) -> DetectedCover? {
        guard let map = EdgeMap(image, longSide: liveSide) else { return nil }
        let lines = LineFinder.lines(in: map, limit: 50)
        guard let best = QuadFinder(map: map, words: []).best(from: lines, keep: 1).first, best.score >= leastScore else { return nil }
        let quad = best.quad.scaled(1 / map.scale)
        let words = WordFinder.words(in: image, fast: true, region: quad.bounds)
        return DetectedCover(quad: turnUpright(quad, words: words, in: image), confidence: confidence(best.score), hasText: words.areOn(quad))
    }

    /// Tightens a live answer onto the full-size frame, for the one frame that is kept.
    static func refined(_ cover: DetectedCover, in image: CGImage) -> DetectedCover {
        var better = cover
        better.quad = SideFitter.fit(cover.quad, in: image)
        return better
    }

    private static func confidence(_ score: Float) -> Double {
        Double(min(1, max(0, 0.4 + 0.6 * (score - leastScore) / (fullScore - leastScore))))
    }

    /// Names the corners so the cover reads the right way up: taller than wide, words left to right.
    private static func turnUpright(_ quad: Quad, words: WordFinder.Words, in image: CGImage) -> Quad {
        let size = CGSize(width: image.width, height: image.height), start = quad.uprightish
        let tall = (0..<4).map(start.turned).filter { (SeenRectangle($0, in: size)?.aspect ?? 0) < 1.0 }
        let reading = words.reading(on: quad) ?? CGVector(dx: 1, dy: 0)
        func agreement(_ q: Quad) -> CGFloat {
            let x = q.topRight.x + q.bottomRight.x - q.topLeft.x - q.bottomLeft.x, y = q.topRight.y + q.bottomRight.y - q.topLeft.y - q.bottomLeft.y
            return (x * reading.dx + y * reading.dy) / max(hypot(x, y), 1)
        }
        return tall.max { agreement($0) < agreement($1) } ?? start
    }

    private static func visionLines(in image: CGImage, on map: EdgeMap) -> [EdgeLine] {
        let rectangles = VNDetectRectanglesRequest()
        rectangles.minimumAspectRatio = 0.4; rectangles.maximumAspectRatio = 0.95
        rectangles.minimumSize = 0.25; rectangles.quadratureTolerance = 35; rectangles.maximumObservations = 4
        let document = VNDetectDocumentSegmentationRequest()
        for request in [rectangles, document] as [VNRequest] { try? VNImageRequestHandler(cgImage: image).perform([request]) }
        let found = (rectangles.results ?? []) + (document.results ?? [])
        return found.flatMap { shape -> [EdgeLine] in
            let corners = [shape.topLeft, shape.topRight, shape.bottomRight, shape.bottomLeft]
                .map { CGPoint(x: $0.x * CGFloat(map.width), y: (1 - $0.y) * CGFloat(map.height)) }
            return (0..<4).map { EdgeLine(Line(through: corners[$0], corners[($0 + 1) % 4]), on: map) }
        }
    }
}

extension Quad {
    func scaled(_ factor: CGFloat) -> Quad { map { CGPoint(x: $0.x * factor, y: $0.y * factor) } }

    var bounds: CGRect {
        let xs = corners.map(\.x), ys = corners.map(\.y)
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }
}
