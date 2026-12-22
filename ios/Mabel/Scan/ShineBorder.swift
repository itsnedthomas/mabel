import SwiftUI

/// The fine white line around a found cover, with a bright streak that runs round its real four corners.
struct ShineBorder: View, Animatable {
    var from: Quad
    var to: Quad
    var progress: CGFloat
    /// Off for Reduce Motion: the line stays, evenly bright.
    var moving = true

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private static let lap = 1.7
    private static let streak = 0.30
    private static let pieces = 36

    var body: some View {
        // Only the cover's own patch of screen is redrawn, not all of it.
        let quad = from.blended(to: to, progress), patch = Self.box(quad).insetBy(dx: -30, dy: -30)
        let outline = Outline(quad.moved(by: CGPoint(x: -patch.minX, y: -patch.minY)))
        TimelineView(.animation(paused: !moving)) { time in
            Canvas { context, _ in
                context.stroke(outline.path, with: .color(.white.opacity(moving ? 0.62 : 0.95)), style: .init(lineWidth: 1.5, lineJoin: .round))
                guard moving else { return }
                let head = time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.lap) / Self.lap
                draw(outline, head: head, width: 10, strength: 0.75, blur: 9, in: context)
                draw(outline, head: head, width: 5, strength: 0.9, blur: 2, in: context)
                draw(outline, head: head, width: 2.5, strength: 1, blur: 0, in: context)
            }
        }
        .frame(width: patch.width, height: patch.height)
        .offset(x: patch.minX, y: patch.minY)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func box(_ quad: Quad) -> CGRect {
        let xs = quad.corners.map(\.x), ys = quad.corners.map(\.y)
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }

    /// The streak is many short pieces, each brighter than the last, because a stroke can't fade along its own length.
    private func draw(_ outline: Outline, head: Double, width: CGFloat, strength: Double, blur: CGFloat, in context: GraphicsContext) {
        var layer = context
        if blur > 0 { layer.addFilter(.blur(radius: blur)) }
        layer.drawLayer { layer in
            for i in 0..<Self.pieces {
                let a = head - Self.streak * (1 - Double(i) / Double(Self.pieces))
                let b = head - Self.streak * (1 - Double(i + 1) / Double(Self.pieces))
                let fade = pow(Double(i + 1) / Double(Self.pieces), 1.7)
                var piece = Path()
                piece.addLines(outline.points(from: a, to: b))
                layer.stroke(piece, with: .color(.white.opacity(fade * strength)),
                             style: .init(lineWidth: width, lineCap: i == Self.pieces - 1 ? .round : .butt, lineJoin: .round))
            }
        }
    }
}

/// A quad's edge measured by distance, so the streak keeps an even speed round long and short sides.
private struct Outline {
    let corners: [CGPoint]
    let starts: [CGFloat]
    let total: CGFloat

    init(_ quad: Quad) {
        corners = quad.corners
        var sum: CGFloat = 0, starts: [CGFloat] = []
        for i in 0..<4 {
            starts.append(sum)
            let a = quad.corners[i], b = quad.corners[(i + 1) % 4]
            sum += hypot(b.x - a.x, b.y - a.y)
        }
        self.starts = starts
        total = max(sum, 1)
    }

    var path: Path {
        var path = Path()
        path.addLines(corners)
        path.closeSubpath()
        return path
    }

    /// Fractions of a lap. A piece that passes a corner includes it, so the streak turns sharply rather than cutting across.
    func points(from a: Double, to b: Double) -> [CGPoint] {
        var out = [point(a)]
        let first = a * total
        let last = b * total
        for lap in -1...1 {
            for (i, start) in starts.enumerated() {
                let d = start + CGFloat(lap) * total
                if d > first, d < last { out.append(corners[i]) }
            }
        }
        out.append(point(b))
        return out
    }

    private func point(_ fraction: Double) -> CGPoint {
        var d = CGFloat(fraction - fraction.rounded(.down)) * total
        for i in 0..<4 {
            let a = corners[i], b = corners[(i + 1) % 4], length = hypot(b.x - a.x, b.y - a.y)
            if d <= length || i == 3 {
                let t = length > 0 ? min(d / length, 1) : 0
                return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
            }
            d -= length
        }
        return corners[0]
    }
}

private extension Quad {
    func moved(by d: CGPoint) -> Quad { map { CGPoint(x: $0.x + d.x, y: $0.y + d.y) } }
}
