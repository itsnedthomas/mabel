import SwiftUI

/// A hole that grows from one point until it uncovers the whole screen.
struct CircleReveal: Shape {
    var centre: CGPoint
    /// 0 is the size of the plus button, 1 reaches the farthest corner.
    var progress: CGFloat
    var startRadius: CGFloat = Theme.Size.tap / 2

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard progress > 0.0001 else { return Path() }
        let far = [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
                   CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY)]
            .map { hypot($0.x - centre.x, $0.y - centre.y) }.max() ?? 0
        let radius = startRadius + (far - startRadius) * progress
        return Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
    }
}
