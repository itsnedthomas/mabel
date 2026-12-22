import CoreGraphics
import SwiftUI
import UIKit

/// The soft light a cover throws on its own page, and the tint it lends to icons, bullets and question bubbles.
/// Only the colour's hue and strength come from the cover. Lightness is fixed per use, so text always reads.
struct CoverLight: Codable, Equatable, Sendable {
    /// OKLCH hue in degrees.
    var hue: Double
    /// 0 for a colourless cover, 1 for a clearly coloured one.
    var strength: Double

    static let neutral = CoverLight(hue: 255, strength: 0.08)

    enum Shade: CaseIterable, Sendable {
        /// Page light, top to bottom, then the glow behind the cover.
        case top, upper, lower, glow
        /// Tiles and bubbles, then what sits on them.
        case tint, bullet, icon, shadow
    }

    /// Lightness and chroma measured from the approved gold page, which is strength 1.
    private static func recipe(_ shade: Shade) -> (lightness: Double, chroma: Double) {
        switch shade {
        case .top: (0.899, 0.048)
        case .upper: (0.934, 0.033)
        case .lower: (0.974, 0.0145)
        case .glow: (0.987, 0.0142)
        case .tint: (0.951, 0.028)
        case .bullet: (0.655, 0.095)
        case .icon: (0.52, 0.092)
        case .shadow: (0.33, 0.055)
        }
    }

    func rgb(_ shade: Shade) -> RGB {
        let (lightness, chroma) = Self.recipe(shade)
        // Icons and bullets keep more colour than the page does, or a quiet cover's would look plain grey.
        let own = shade == .bullet || shade == .icon ? strength.squareRoot() : strength
        return RGB(lightness: lightness, chroma: chroma * own, hue: hue)
    }

    func colour(_ shade: Shade) -> Color {
        let rgb = rgb(shade)
        return Color(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

extension CoverLight {
    /// Finds the cover's most characteristic colour: the hue most of its coloured parts share, ignoring paper, ink and glare.
    init(cover: CGImage) {
        let pixels = Self.sample(cover)
        guard !pixels.isEmpty else { self = .neutral; return }

        let bins = 36
        var weights = [Double](repeating: 0, count: bins)
        var chromas = [[Double]](repeating: [], count: bins)
        for pixel in pixels where pixel.chroma > 0.03 && pixel.lightness > 0.15 && pixel.lightness < 0.97 {
            let bin = Int(pixel.hue / 10) % bins
            // Capped so a small bright badge can't outvote the colour the cover is known for.
            weights[bin] += min(pixel.chroma, 0.09) * min(1, pixel.lightness / 0.35)
            chromas[bin].append(pixel.chroma)
        }
        func around(_ bin: Int) -> [Int] { [(bin + bins - 1) % bins, bin, (bin + 1) % bins] }
        let spread = (0..<bins).map { around($0).reduce(0) { $0 + weights[$1] } }
        let best = spread.indices.max { spread[$0] < spread[$1] } ?? 0
        let share = spread[best] / (Double(pixels.count) * 0.09)

        guard share > 0.012 else { self = Self.paper(pixels); return }
        let near = around(best)
        let offset = near.enumerated().reduce(0) { $0 + weights[$1.element] * Double($1.offset - 1) * 10 } / spread[best]
        let strongest = near.flatMap { chromas[$0] }.sorted()
        let chroma = strongest[Int(Double(strongest.count - 1) * 0.9)]
        hue = (Double(best) * 10 + 5 + offset + 360).truncatingRemainder(dividingBy: 360)
        // Steep, so the gold of a printed title lights the page fully while a dull cover only hints at its colour.
        strength = min(1, pow(chroma / 0.051, 4))
    }

    init(cover: UIImage) {
        if let image = cover.cgImage { self.init(cover: image) } else { self = .neutral }
    }

    /// Black, white and grey covers keep the faint warmth or coolness of their paper, and nothing more.
    private static func paper(_ pixels: [LCH]) -> CoverLight {
        let a = pixels.reduce(0) { $0 + $1.chroma * cos($1.hue * .pi / 180) } / Double(pixels.count)
        let b = pixels.reduce(0) { $0 + $1.chroma * sin($1.hue * .pi / 180) } / Double(pixels.count)
        let chroma = (a * a + b * b).squareRoot()
        guard chroma > 0.004 else { return .neutral }
        let hue = (atan2(b, a) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
        return CoverLight(hue: hue, strength: min(0.3, chroma / 0.048))
    }

    private static func sample(_ image: CGImage) -> [LCH] {
        let width = 96, height = 144
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            // Averaging would wash out dotted or finely printed colour.
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return [] }
        return stride(from: 0, to: bytes.count, by: 4).map {
            LCH(RGB(red: Double(bytes[$0]) / 255, green: Double(bytes[$0 + 1]) / 255, blue: Double(bytes[$0 + 2]) / 255))
        }
    }
}

/// sRGB, 0 to 1.
struct RGB: Equatable, Sendable {
    var red: Double, green: Double, blue: Double

    init(red: Double, green: Double, blue: Double) {
        self.red = red; self.green = green; self.blue = blue
    }

    /// OKLCH to sRGB, giving up colour rather than lightness when the screen can't show both.
    init(lightness: Double, chroma: Double, hue: Double) {
        var chroma = chroma
        var linear = Self.linear(lightness, chroma, hue)
        while chroma > 0, linear.contains(where: { $0 < -0.0005 || $0 > 1.0005 }) {
            chroma = max(0, chroma - 0.002)
            linear = Self.linear(lightness, chroma, hue)
        }
        let encoded = linear.map { value -> Double in
            let value = min(1, max(0, value))
            return value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055
        }
        self.init(red: encoded[0], green: encoded[1], blue: encoded[2])
    }

    private static func linear(_ lightness: Double, _ chroma: Double, _ hue: Double) -> [Double] {
        let a = chroma * cos(hue * .pi / 180), b = chroma * sin(hue * .pi / 180)
        let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
        return [4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s]
    }

    var linearParts: [Double] {
        [red, green, blue].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
    }

    /// The WCAG contrast ratio, 1 to 21.
    func contrast(with other: RGB) -> Double {
        func luminance(_ colour: RGB) -> Double {
            let parts = colour.linearParts
            return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
        }
        let pair = [luminance(self), luminance(other)].sorted()
        return (pair[1] + 0.05) / (pair[0] + 0.05)
    }
}

private struct LCH {
    var lightness: Double, chroma: Double, hue: Double

    init(_ colour: RGB) {
        let c = colour.linearParts
        let l = cbrt(0.4122214708 * c[0] + 0.5363325363 * c[1] + 0.0514459929 * c[2])
        let m = cbrt(0.2119034982 * c[0] + 0.6806995451 * c[1] + 0.1073969566 * c[2])
        let s = cbrt(0.0883024619 * c[0] + 0.2817188376 * c[1] + 0.6299787005 * c[2])
        let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let b = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        chroma = (a * a + b * b).squareRoot()
        hue = (atan2(b, a) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }
}
