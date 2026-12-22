import Accelerate
import CoreGraphics

/// Where the edges in an image are and which way they run, at a small working size.
///
/// Each pixel holds how strongly it looks like a line (0 to 1) as a doubled-angle vector, so asking "is there an edge
/// here running along this side?" is one dot product. Strength is measured against the image's own noise, not in grey
/// levels, because a white cover on a white desk differs by only two or three levels yet does so for a thousand pixels.
struct EdgeMap: Sendable {
    let width: Int
    let height: Int
    /// Working pixels per original pixel.
    let scale: CGFloat
    /// Strength × cos 2θ and strength × sin 2θ, where θ is the angle across the edge.
    private(set) var across: [Float]
    private(set) var slant: [Float]
    /// Raw edge energy in noise units, for finding the exact position of an edge.
    private(set) var energy: [Float]
    /// Brightness, red minus green, and yellow minus blue, each divided by its own noise.
    private(set) var planes: [[Float]]

    /// How many times the noise an edge must be to count half.
    private static let halfStrength: Float = 4

    init?(_ image: CGImage, longSide: Int) {
        let scale = min(1, CGFloat(longSide) / CGFloat(max(image.width, image.height)))
        let width = Int((CGFloat(image.width) * scale).rounded()), height = Int((CGFloat(image.height) * scale).rounded())
        guard width > 40, height > 40 else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }

        self.width = width; self.height = height; self.scale = scale
        let count = width * height
        let red = Self.channel(pixels, 0, count), green = Self.channel(pixels, 1, count), blue = Self.channel(pixels, 2, count)
        let brightness = vDSP.multiply(1 / 3, vDSP.add(vDSP.add(red, green), blue))
        let redGreen = vDSP.subtract(red, green)
        let yellowBlue = vDSP.subtract(vDSP.multiply(0.5, vDSP.add(red, green)), blue)

        planes = []
        var xx = [Float](repeating: 0, count: count), yy = xx, xy = xx
        for plane in [brightness, redGreen, yellowBlue] {
            var smooth = Self.blur(plane, width, height, Self.gauss5)
            var (gx, gy) = Self.gradient(smooth, width, height)
            var size = vDSP.add(multiplication: (gx, gx), multiplication: (gy, gy))
            size = vForce.sqrt(size)
            // A quiet part of the picture shows the noise. The floor stops a perfectly flat drawing dividing by zero.
            let noise = max(Self.percentile(size, 0.3), 0.12)
            smooth = vDSP.divide(smooth, noise); gx = vDSP.divide(gx, noise); gy = vDSP.divide(gy, noise)
            xx = vDSP.add(multiplication: (gx, gx), xx)
            yy = vDSP.add(multiplication: (gy, gy), yy)
            xy = vDSP.add(multiplication: (gx, gy), xy)
            planes.append(smooth)
        }
        energy = vForce.sqrt(vDSP.add(xx, yy))
        // Averaging the products (not the gradients) keeps true edges and cancels noise that points every which way.
        xx = Self.blur(xx, width, height, Self.gauss5)
        yy = Self.blur(yy, width, height, Self.gauss5)
        xy = Self.blur(xy, width, height, Self.gauss5)
        let total = vDSP.add(Self.halfStrength * Self.halfStrength, vDSP.add(xx, yy))
        across = vDSP.divide(vDSP.subtract(xx, yy), total)
        slant = vDSP.divide(vDSP.multiply(2, xy), total)
    }

    /// How well pixel (x, y) backs an edge whose normal has this doubled angle: -1...1.
    @inline(__always)
    func support(_ x: Int, _ y: Int, _ cos2: Float, _ sin2: Float) -> Float {
        guard x >= 0, y >= 0, x < width, y < height else { return 0 }
        let i = y * width + x
        return across[i] * cos2 + slant[i] * sin2
    }

    // MARK: Whole-image arithmetic, all in Accelerate so debug builds stay usable on a phone.

    private static let gauss5: [Float] = [0.0625, 0.25, 0.375, 0.25, 0.0625]

    private static func channel(_ pixels: [UInt8], _ offset: Int, _ count: Int) -> [Float] {
        var out = [Float](repeating: 0, count: count)
        pixels.withUnsafeBufferPointer { vDSP_vfltu8($0.baseAddress! + offset, 4, &out, 1, vDSP_Length(count)) }
        return out
    }

    private static func blur(_ plane: [Float], _ width: Int, _ height: Int, _ kernel: [Float]) -> [Float] {
        var out = [Float](repeating: 0, count: plane.count)
        plane.withUnsafeBufferPointer { source in
            out.withUnsafeMutableBufferPointer { target in
                var from = vImage_Buffer(data: UnsafeMutableRawPointer(mutating: source.baseAddress!), height: vImagePixelCount(height),
                                         width: vImagePixelCount(width), rowBytes: width * 4)
                var to = vImage_Buffer(data: target.baseAddress!, height: vImagePixelCount(height),
                                       width: vImagePixelCount(width), rowBytes: width * 4)
                vImageSepConvolve_PlanarF(&from, &to, nil, 0, 0, kernel, UInt32(kernel.count), kernel, UInt32(kernel.count),
                                          0, 0, vImage_Flags(kvImageEdgeExtend))
            }
        }
        return out
    }

    private static func gradient(_ plane: [Float], _ width: Int, _ height: Int) -> ([Float], [Float]) {
        let count = plane.count
        var gx = [Float](repeating: 0, count: count), gy = gx
        plane.withUnsafeBufferPointer { p in
            let base = p.baseAddress!
            gx.withUnsafeMutableBufferPointer { vDSP_vsub(base, 1, base + 2, 1, $0.baseAddress! + 1, 1, vDSP_Length(count - 2)) }
            gy.withUnsafeMutableBufferPointer { vDSP_vsub(base, 1, base + 2 * width, 1, $0.baseAddress! + width, 1, vDSP_Length(count - 2 * width)) }
        }
        // The differences wrap from one row to the next at the left and right edges.
        for y in 0..<height { gx[y * width] = 0; gx[y * width + width - 1] = 0 }
        return (gx, gy)
    }

    private static func percentile(_ values: [Float], _ fraction: Float) -> Float {
        var sample = stride(from: 0, to: values.count, by: 23).map { values[$0] }
        vDSP.sort(&sample, sortOrder: .ascending)
        return sample[Int(Float(sample.count - 1) * fraction)]
    }
}
