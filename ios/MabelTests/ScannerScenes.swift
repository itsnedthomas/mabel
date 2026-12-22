import CoreGraphics
import CoreImage
import CoreText
import Foundation
import simd
@testable import Mabel

/// Makes photos of books whose corners are known exactly: a cover on a block of pages, on a table, seen by a tilted
/// camera, with shading, a shadow, blur and noise.
struct ScannerScene {
    enum Table: CaseIterable { case white, wood, dark, grey, cloth }

    var image: CGImage
    var quad: Quad
    var table: Table

    static let size = CGSize(width: 1200, height: 1600)

    static func make(cover: CGImage, table: Table, seed: UInt64) -> ScannerScene {
        var dice = Dice(seed: seed)
        while true {
            let roll = dice.next(-25, 25) * .pi / 180
            let tilt = dice.next(0, 38) * .pi / 180, about = dice.next(0, 2 * .pi)
            let turn = simd_quatd(angle: tilt, axis: SIMD3(cos(about), sin(about), 0)) * simd_quatd(angle: roll, axis: SIMD3(0, 0, 1))
            let half = SIMD2(Double(cover.width) / Double(cover.height) / 2, 0.5)
            let centre = SIMD3(dice.next(-0.12, 0.12), dice.next(-0.12, 0.12), dice.next(1.15, 1.7)), thick = dice.next(0.03, 0.12)
            let focal = Double(size.height * SeenRectangle.focalLength)
            func seen(_ x: Double, _ y: Double, _ z: Double) -> CGPoint {
                let p = turn.act(SIMD3(x * half.x * 2, y * half.y * 2, z)) + centre
                return CGPoint(x: Double(size.width) / 2 + p.x / p.z * focal, y: Double(size.height) / 2 + p.y / p.z * focal)
            }
            let around = [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)]
            let top = around.map { seen($0.0, $0.1, 0) }, base = around.map { seen($0.0, $0.1, thick) }
            let frame = CGRect(origin: .zero, size: size).insetBy(dx: 15, dy: 15)
            guard top.allSatisfy(frame.contains) else { continue }
            let quad = Quad(top[0], top[1], top[2], top[3])
            return ScannerScene(image: paint(cover, quad, base: base, table: table, dice: &dice), quad: quad, table: table)
        }
    }

    private static func paint(_ cover: CGImage, _ quad: Quad, base: [CGPoint], table: Table, dice: inout Dice) -> CGImage {
        let context = canvas(size)
        func grey(_ v: Double, _ warm: Double = 0) -> CGColor { CGColor(red: v + warm, green: v, blue: v - warm, alpha: 1) }
        let whole = CGRect(origin: .zero, size: size)
        switch table {
        case .white: context.setFillColor(grey(0.86, 0.01)); context.fill(whole)
        case .grey: context.setFillColor(grey(0.5)); context.fill(whole)
        case .dark: context.setFillColor(grey(0.13, 0.015)); context.fill(whole)
        case .cloth:
            context.setFillColor(CGColor(red: 0.3, green: 0.36, blue: 0.42, alpha: 1)); context.fill(whole)
            for _ in 0..<9000 {
                context.setStrokeColor(grey(dice.next(0.2, 0.6)).copy(alpha: 0.2)!)
                let p = CGPoint(x: dice.next(0, 1200), y: dice.next(0, 1600))
                context.strokeLineSegments(between: [p, CGPoint(x: p.x + dice.next(-9, 9), y: p.y + dice.next(-9, 9))])
            }
        case .wood:
            context.setFillColor(CGColor(red: 0.55, green: 0.38, blue: 0.24, alpha: 1)); context.fill(whole)
            for _ in 0..<260 {
                context.setStrokeColor(CGColor(red: 0.35, green: 0.22, blue: 0.12, alpha: dice.next(0.05, 0.3)))
                context.setLineWidth(dice.next(1, 5))
                let y = dice.next(-100, 1700), bend = dice.next(-40, 40)
                context.move(to: CGPoint(x: 0, y: y))
                context.addCurve(to: CGPoint(x: 1200, y: y + bend), control1: CGPoint(x: 400, y: y + bend), control2: CGPoint(x: 800, y: y - bend))
                context.strokePath()
            }
        }
        // Desk clutter that has straight sides of its own.
        for _ in 0..<3 {
            context.saveGState()
            context.translateBy(x: dice.next(0, 1200), y: dice.next(0, 1) < 0.5 ? dice.next(-60, 150) : dice.next(1450, 1660))
            context.rotate(by: dice.next(-1, 1))
            context.setFillColor(grey(dice.next(0.1, 0.95)))
            context.fill(CGRect(x: -150, y: -90, width: dice.next(120, 420), height: dice.next(60, 200)))
            context.restoreGState()
        }
        // The shadow, then the block of pages, then the cover on top.
        context.saveGState()
        context.setShadow(offset: CGSize(width: dice.next(-14, 14), height: dice.next(-18, 4)), blur: 28, color: CGColor(gray: 0, alpha: 0.55))
        context.setFillColor(grey(0.5)); context.addLines(between: base); context.closePath(); context.fillPath()
        context.restoreGState()
        for side in 0..<4 {
            context.setFillColor(side == 3 ? grey(0.45) : grey(dice.next(0.6, 0.8), 0.04))
            context.addLines(between: [quad.corners[side], quad.corners[(side + 1) % 4], base[(side + 1) % 4], base[side]])
            context.closePath(); context.fillPath()
        }

        func flip(_ p: CGPoint) -> CIVector { CIVector(x: p.x, y: size.height - p.y) }
        let warped = CIImage(cgImage: cover).applyingFilter("CIPerspectiveTransform", parameters: [
            "inputTopLeft": flip(quad.topLeft), "inputTopRight": flip(quad.topRight),
            "inputBottomRight": flip(quad.bottomRight), "inputBottomLeft": flip(quad.bottomLeft)
        ])
        let shade = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: dice.next(0, 1200), y: 0), "inputPoint1": CIVector(x: dice.next(0, 1200), y: 1600),
            "inputColor0": CIColor(red: 1, green: 0.99, blue: 0.96), "inputColor1": CIColor(red: 0.72, green: 0.73, blue: 0.76)
        ])!.outputImage!.cropped(to: whole)
        let grain = CIFilter(name: "CIRandomGenerator")!.outputImage!
            .transformed(by: CGAffineTransform(translationX: dice.next(-900, 0), y: dice.next(-900, 0)))
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0.035), "inputGVector": CIVector(x: 0, y: 0.035), "inputBVector": CIVector(x: 0, y: 0, z: 0.035),
                "inputAVector": CIVector(x: 0), "inputBiasVector": CIVector(x: -0.0175, y: -0.0175, z: -0.0175, w: 1)
            ]).cropped(to: whole)
        let scene = warped.composited(over: CIImage(cgImage: context.makeImage()!))
            .applyingFilter("CIMultiplyCompositing", parameters: ["inputBackgroundImage": shade])
            .clampedToExtent().applyingGaussianBlur(sigma: dice.next(0.6, 1.6)).cropped(to: whole)
            .applyingFilter("CILinearDodgeBlendMode", parameters: ["inputBackgroundImage": grain]).cropped(to: whole)
        return CIContext(options: [.workingColorSpace: NSNull()]).createCGImage(scene, from: whole)!
    }

    /// A bitmap that counts down from the top left, like everything else in the scanner.
    static func canvas(_ size: CGSize) -> CGContext {
        let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.translateBy(x: 0, y: size.height); context.scaleBy(x: 1, y: -1)
        return context
    }

    /// A made-up cover, so no publisher's artwork needs to live in the project.
    static func drawnCover(title: [String], author: String, paper: CGColor, ink: CGColor) -> CGImage {
        let size = CGSize(width: 580, height: 900), context = canvas(size)
        context.setFillColor(paper); context.fill(CGRect(origin: .zero, size: size))
        func write(_ text: String, height: CGFloat, at y: CGFloat) {
            let font = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, height, nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink
            ]))
            context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            context.textPosition = CGPoint(x: (size.width - CTLineGetTypographicBounds(line, nil, nil, nil)) / 2, y: y)
            CTLineDraw(line, context)
        }
        for (i, word) in title.enumerated() { write(word, height: 100, at: 240 + CGFloat(i) * 120) }
        context.setFillColor(ink); context.fillEllipse(in: CGRect(x: 230, y: 570, width: 120, height: 120))
        write(author, height: 44, at: 820)
        return context.makeImage()!
    }
}

/// The same throw every time for the same seed, so a failure can be looked at again.
struct Dice {
    private var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }

    mutating func next(_ low: Double, _ high: Double) -> Double {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return low + (high - low) * Double(state >> 11) / Double(1 << 53)
    }
}
