import CoreGraphics

/// Where a still photo sits on screen so the whole cover shows, whatever shape the photo is.
struct FrameFit: Equatable {
    var scale: CGFloat
    var offset: CGPoint

    func point(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * scale + offset.x, y: p.y * scale + offset.y) }

    func rect(_ image: CGSize) -> CGRect {
        CGRect(x: offset.x, y: offset.y, width: image.width * scale, height: image.height * scale)
    }

    /// The camera fills the screen, but a picked photo is often wider than the phone and filling would cut the cover off.
    static func showing(_ quad: Quad?, image: CGSize, screen: CGSize) -> FrameFit {
        let fill = max(screen.width / image.width, screen.height / image.height)
        let whole = CGRect(origin: .zero, size: image)
        guard let quad else { return FrameFit(scale: fill, offset: centred(whole, at: fill, in: screen)) }
        let xs = quad.corners.map(\.x), ys = quad.corners.map(\.y)
        let box = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
        let scale = min(fill, (screen.width - 56) / box.width, screen.height * 0.58 / box.height)
        var offset = centred(box, at: scale, in: screen)
        offset.x = clamp(offset.x, image.width * scale, screen.width)
        offset.y = clamp(offset.y, image.height * scale, screen.height)
        return FrameFit(scale: scale, offset: offset)
    }

    private static func centred(_ box: CGRect, at scale: CGFloat, in screen: CGSize) -> CGPoint {
        CGPoint(x: screen.width / 2 - box.midX * scale, y: screen.height / 2 - box.midY * scale)
    }

    /// Keeps the photo's edge off screen where the photo is big enough to cover it.
    private static func clamp(_ offset: CGFloat, _ length: CGFloat, _ screen: CGFloat) -> CGFloat {
        length >= screen ? min(0, max(screen - length, offset)) : offset
    }
}
