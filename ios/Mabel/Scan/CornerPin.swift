import SwiftUI

/// Pins a flat rectangle's corners to any four points, with true perspective.
///
/// The transform is worked out afresh on every frame from the blended corners, so a tilted cover really flattens
/// instead of fading into a flat copy.
struct CornerPin: GeometryEffect {
    var from: Quad
    var to: Quad
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        Homography.projection(size, to: from.blended(to: to, progress)) ?? ProjectionTransform()
    }
}

enum Homography {
    /// Maps a rectangle at the origin onto the quad. Nil when the corners have collapsed into a line.
    static func projection(_ size: CGSize, to quad: Quad) -> ProjectionTransform? {
        guard size.width > 0, size.height > 0 else { return nil }
        let (p0, p1, p2, p3) = (quad.topLeft, quad.topRight, quad.bottomRight, quad.bottomLeft)
        let dx1 = p1.x - p2.x, dx2 = p3.x - p2.x, dx3 = p0.x - p1.x + p2.x - p3.x
        let dy1 = p1.y - p2.y, dy2 = p3.y - p2.y, dy3 = p0.y - p1.y + p2.y - p3.y
        let area = dx1 * dy2 - dx2 * dy1
        guard abs(area) > 0.0001 else { return nil }
        let g = (dx3 * dy2 - dx2 * dy3) / area
        let h = (dx1 * dy3 - dx3 * dy1) / area
        let (w, ht) = (size.width, size.height)

        var t = ProjectionTransform()
        t.m11 = (p1.x - p0.x + g * p1.x) / w; t.m12 = (p1.y - p0.y + g * p1.y) / w; t.m13 = g / w
        t.m21 = (p3.x - p0.x + h * p3.x) / ht; t.m22 = (p3.y - p0.y + h * p3.y) / ht; t.m23 = h / ht
        t.m31 = p0.x; t.m32 = p0.y; t.m33 = 1
        return t
    }

    static func apply(_ t: ProjectionTransform, to p: CGPoint) -> CGPoint {
        let w = p.x * t.m13 + p.y * t.m23 + t.m33
        return CGPoint(x: (p.x * t.m11 + p.y * t.m21 + t.m31) / w, y: (p.x * t.m12 + p.y * t.m22 + t.m32) / w)
    }
}
