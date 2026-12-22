import CoreGraphics
import Foundation

/// Decides the moment the camera should freeze: a clear, book-shaped cover with words on it, held still.
/// Fed one observation per frame, it says yes once and then stays quiet until reset.
///
/// It looks at the last half second as a whole, so it works the same at 10 frames a second or 60, and a few frames where
/// the outline flickers don't start the wait again.
struct FreezeGate: Sendable {
    /// How sure the detector must be, 0 to 1.
    static let leastConfidence = 0.45
    /// The least share of the frame the cover may fill.
    static let leastArea: CGFloat = 0.12
    /// Width over height, once the tilt is taken out.
    static let bookShape: ClosedRange<CGFloat> = 0.5...0.9
    /// How near a corner may come to the frame's edge, as a share of the frame's width.
    static let edgeMargin: CGFloat = 0.005
    /// How long the cover must be held still, in seconds.
    static let stillTime: TimeInterval = 0.5
    /// How far a corner may wander in that time, as a share of the cover's size.
    static let stillMovement: CGFloat = 0.04
    /// The share of frames in that time that must agree with the newest one. The rest may be flicker.
    static let leastAgreement = 0.7
    /// The share of the agreeing frames that must have words on them: reading comes and goes more than edges do.
    static let leastWithText = 0.3
    /// Fewer looks than this in the still time isn't enough to call it still.
    static let leastFrames = 3
    /// A longer wait between frames than this means we don't know what happened in between.
    static let longestGap: TimeInterval = 0.6

    private struct Look { let time: TimeInterval, quad: Quad?, hasText: Bool }

    private var looks: [Look] = []
    private(set) var hasFired = false

    mutating func reset() { self = FreezeGate() }

    /// True on the one frame that should be frozen.
    mutating func observe(_ cover: DetectedCover?, frame: CGSize, at time: TimeInterval) -> Bool {
        guard !hasFired else { return false }
        if let last = looks.last, time - last.time > Self.longestGap { looks = [] }
        let good = cover.flatMap { Self.isGood($0, in: frame) ? $0 : nil }
        looks.append(Look(time: time, quad: good?.quad, hasText: good?.hasText ?? false))
        // Keep one look from just before the still time began, so what's left covers all of it.
        while looks.count > 1, time - looks[1].time >= Self.stillTime { looks.removeFirst() }

        guard let quad = good?.quad, looks.count >= Self.leastFrames, time - looks[0].time >= Self.stillTime - 0.001 else { return false }
        let limit = quad.area.squareRoot() * Self.stillMovement
        let agreeing = looks.filter { $0.quad.map { $0.farthestCorner(from: quad) <= limit } ?? false }
        guard Double(agreeing.count) >= Self.leastAgreement * Double(looks.count),
              Double(agreeing.count(where: \.hasText)) >= Self.leastWithText * Double(agreeing.count) else { return false }
        hasFired = true
        return true
    }

    /// Clear, big enough, whole and book-shaped. Words are counted over time, not here.
    static func isGood(_ cover: DetectedCover, in frame: CGSize) -> Bool {
        guard cover.confidence >= leastConfidence, cover.quad.area >= leastArea * frame.width * frame.height,
              let seen = SeenRectangle(cover.quad, in: frame), bookShape.contains(seen.aspect) else { return false }
        let margin = frame.width * edgeMargin
        return cover.quad.corners.allSatisfy(CGRect(origin: .zero, size: frame).insetBy(dx: margin, dy: margin).contains)
    }
}
