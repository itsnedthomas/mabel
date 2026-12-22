import CoreGraphics
import Foundation
import UIKit

/// Finds the publisher's own picture of the cover that was just scanned.
///
/// A book has many editions, so each candidate's layout is laid over the scan and compared. Only a clear match is used:
/// the scan itself is better than the right book in the wrong clothes.
enum Artwork {
    /// On real scans the right edition scored 0.55 to 0.86, and every other one 0.38 or less.
    static let leastLikeness = 0.46
    private static let width = 32, height = 48, border = 3

    static func find(for scan: CGImage, among addresses: [String], session: URLSession = .shared) async -> UIImage? {
        let urls = addresses.compactMap(URL.init(string:)).filter { $0.scheme == "https" && $0.host()?.hasSuffix(".mzstatic.com") == true }
        let pictures = await withTaskGroup { group in
            for url in urls.prefix(8) {
                group.addTask { () -> UIImage? in
                    guard let (data, response) = try? await session.data(for: URLRequest(url: url, timeoutInterval: 12)),
                          (response as? HTTPURLResponse)?.statusCode == 200, let image = UIImage(data: data) else { return nil }
                    // Decoded now, so showing it doesn't stutter.
                    return await image.byPreparingForDisplay()
                }
            }
            return await group.reduce(into: [UIImage]()) { if let image = $1 { $0.append(image) } }
        }
        return best(for: scan, among: pictures)
    }

    static func best(for scan: CGImage, among pictures: [UIImage]) -> UIImage? {
        guard let seen = greys(scan) else { return nil }
        return pictures.compactMap { picture in picture.cgImage.flatMap(greys).map { (picture, likeness(seen, $0)) } }
            .filter { $0.1 >= leastLikeness }
            .max { $0.1 < $1.1 }?.0
    }

    static func likeness(_ a: CGImage, _ b: CGImage) -> Double {
        guard let a = greys(a), let b = greys(b) else { return 0 }
        return likeness(a, b)
    }

    /// How alike two small grey pictures are, 1 for the same, whatever the light. Tried at small shifts, as a scan is never trimmed exactly.
    private static func likeness(_ a: [Double], _ b: [Double]) -> Double {
        var best = -1.0
        for down in -2...2 {
            for across in -2...2 {
                var count = 0.0, sumA = 0.0, sumB = 0.0, squareA = 0.0, squareB = 0.0, both = 0.0
                for row in border..<height - border {
                    for column in border..<width - border {
                        let x = a[row * width + column], y = b[(row + down) * width + column + across]
                        count += 1; sumA += x; sumB += y; squareA += x * x; squareB += y * y; both += x * y
                    }
                }
                let spread = ((squareA - sumA * sumA / count) * (squareB - sumB * sumB / count)).squareRoot()
                if spread > 1 { best = max(best, (both - sumA * sumB / count) / spread) }
            }
        }
        return best
    }

    private static func greys(_ image: CGImage) -> [Double]? {
        var pixels = [UInt8](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? pixels.map(Double.init) : nil
    }
}
