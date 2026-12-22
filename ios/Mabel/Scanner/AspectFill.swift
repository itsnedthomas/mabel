import CoreGraphics

/// Where an image's pixels land when it fills a view and the overflow is cropped, centred. The same sum the camera
/// preview does, so an outline drawn with this sits exactly on the preview.
struct AspectFill: Equatable, Sendable {
    let scale: CGFloat
    let origin: CGPoint

    init(image: CGSize, view: CGSize) {
        scale = max(view.width / max(image.width, 1), view.height / max(image.height, 1))
        origin = CGPoint(x: (view.width - image.width * scale) / 2, y: (view.height - image.height * scale) / 2)
    }

    func toView(_ pixel: CGPoint) -> CGPoint { CGPoint(x: origin.x + pixel.x * scale, y: origin.y + pixel.y * scale) }
    func toImage(_ point: CGPoint) -> CGPoint { CGPoint(x: (point.x - origin.x) / scale, y: (point.y - origin.y) / scale) }
    func toView(_ quad: Quad) -> Quad { quad.map(toView) }
}
