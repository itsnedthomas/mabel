import CoreImage

/// A small, already blurred copy of a photo. Stretched over the real one it looks the same as blurring it, for almost no work.
enum Softened {
    private static let context = CIContext()

    static func copy(of image: CGImage, side: CGFloat = 240) -> CGImage? {
        let scale = side / CGFloat(max(image.width, image.height))
        let small = CIImage(cgImage: image).applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": scale])
        return context.createCGImage(small.clampedToExtent().applyingGaussianBlur(sigma: side * 0.016), from: small.extent.integral)
    }
}
