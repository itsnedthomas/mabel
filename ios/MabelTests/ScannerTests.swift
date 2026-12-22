import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Mabel

private final class BundleMarker {}

private func photo(_ name: String) throws -> CGImage {
    let url = try #require(Bundle(for: BundleMarker.self).url(forResource: name, withExtension: "jpg", subdirectory: "Fixtures"))
    return try #require(ImageLoader.upright(Data(contentsOf: url)))
}

private func quad(_ v: [CGFloat]) -> Quad {
    Quad(CGPoint(x: v[0], y: v[1]), CGPoint(x: v[2], y: v[3]), CGPoint(x: v[4], y: v[5]), CGPoint(x: v[6], y: v[7]))
}

/// Pictures for a person to look at; a test run can't judge "square and upright" as well as an eye can.
private func export(_ image: CGImage, _ name: String) {
    let folder = URL(fileURLWithPath: "/tmp/mabel-scanner")
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    guard let file = CGImageDestinationCreateWithURL(folder.appending(path: name) as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(file, image, nil)
    CGImageDestinationFinalize(file)
}

/// Each corner three times life size with the found outline over it.
private func cornerCloseUps(_ image: CGImage, _ quad: Quad) -> CGImage {
    let sheet = ScannerScene.canvas(CGSize(width: 1920, height: 480))
    for (i, corner) in quad.corners.enumerated() {
        sheet.saveGState()
        sheet.clip(to: CGRect(x: i * 480, y: 0, width: 476, height: 480))
        sheet.translateBy(x: CGFloat(i) * 480 + 240, y: 240)
        sheet.scaleBy(x: 3, y: 3)
        sheet.translateBy(x: -corner.x, y: -corner.y)
        sheet.saveGState()
        sheet.translateBy(x: 0, y: CGFloat(image.height)); sheet.scaleBy(x: 1, y: -1)
        sheet.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        sheet.restoreGState()
        sheet.setStrokeColor(CGColor(red: 1, green: 0, blue: 0.4, alpha: 1)); sheet.setLineWidth(0.7)
        sheet.addLines(between: quad.corners); sheet.closePath(); sheet.strokePath()
        sheet.restoreGState()
    }
    return sheet.makeImage()!
}

@Suite(.serialized) struct ScannerPhotoTests {
    /// Marked by hand on the upright 1200 × 1600 photos, good to about 10 px.
    static let marked: [(String, [CGFloat])] = [
        ("1832", [297, 343, 990, 229, 1005, 1590, 118, 1422]),
        ("1833", [278, 322, 970, 279, 1081, 1488, 225, 1481]),
        ("1834", [252, 320, 897, 288, 1025, 1411, 222, 1437]),
        // The right side is white on white and the top crosses a keyboard. Corners are where the sides would meet, as the real ones are rounded.
        ("1838", [139, 580, 619, 483, 1181, 1104, 352, 1493])
    ]

    @Test(arguments: marked) func findsTheCorners(name: String, corners: [CGFloat]) async throws {
        let image = try photo(name), truth = quad(corners)
        let cover = try #require(await CoverDetector.detect(in: image))
        let errors = zip(cover.quad.corners, truth.corners).map { Int(hypot($0.x - $1.x, $0.y - $1.y).rounded()) }
        print("SCAN \(name) corner errors px (TL TR BR BL): \(errors), confidence \(cover.confidence)")
        #expect(errors.max()! <= 40)
        #expect(cover.hasText)
        #expect(cover.confidence > FreezeGate.leastConfidence)

        let flat = try #require(CoverStraightener.straighten(image, cover.quad))
        #expect((0.55...0.85).contains(CGFloat(flat.width) / CGFloat(flat.height)))
        // Straight and the right way up means the words on it read level.
        let reading = try #require(WordFinder.words(in: flat, fast: false).reading(on: Quad(rect: CGRect(x: 0, y: 0, width: flat.width, height: flat.height))))
        #expect(reading.dx > 0.995)
        export(flat, "\(name)-flat.jpg")
        export(cornerCloseUps(image, cover.quad), "\(name)-corners.jpg")
    }

    /// Not 1838: its two faint sides need the slower search.
    @Test(arguments: marked.prefix(3)) func findsTheCornersLive(name: String, corners: [CGFloat]) throws {
        let image = try photo(name)
        _ = CoverDetector.detectLive(in: image)
        let clock = ContinuousClock()
        var cover: DetectedCover?
        let time = clock.measure { for _ in 0..<5 { cover = CoverDetector.detectLive(in: image) } } / 5
        let error = try #require(cover).quad.farthestCorner(from: quad(corners))
        print("SCAN \(name) live: worst corner \(Int(error)) px, \(time) a frame (simulator, debug build)")
        #expect(error <= 40)
        #expect(cover!.hasText)
    }

    @Test func turnsASidewaysPhotoOfABook() async throws {
        // The book lies on its side in the frame: the words, not the picture's top, say which corner is top left.
        let image = try photo("1833")
        let turned = CIImage(cgImage: image).oriented(.right)
        let sideways = try #require(CIContext().createCGImage(turned, from: turned.extent))
        let cover = try #require(await CoverDetector.detect(in: sideways))
        let truth = quad(Self.marked[1].1).map { CGPoint(x: 1600 - $0.y, y: $0.x) }
        #expect(cover.quad.farthestCorner(from: truth) <= 40)
    }
}

@Suite(.serialized) struct ScannerNothingTests {
    @Test(arguments: [
        ("1833", CGRect(x: 0, y: 0, width: 600, height: 300)), ("1833", CGRect(x: 560, y: 0, width: 640, height: 260)),
        ("1834", CGRect(x: 380, y: 0, width: 820, height: 270)), ("1838", CGRect(x: 0, y: 0, width: 1200, height: 470)),
        ("1832", CGRect(x: 1020, y: 420, width: 180, height: 1100)), ("1838", CGRect(x: 780, y: 560, width: 420, height: 500))
    ]) func desksHaveNoCover(name: String, area: CGRect) async throws {
        let desk = try #require(try photo(name).cropping(to: area))
        let cover = await CoverDetector.detect(in: desk)
        #expect(cover == nil, "found \(String(describing: cover)) in \(name) \(area)")
        #expect(!(CoverDetector.detectLive(in: desk).map { $0.hasText && FreezeGate.isGood($0, in: area.size) } ?? false))
    }

    @Test func plainPicturesHaveNoCover() async throws {
        let size = CGSize(width: 900, height: 1200), whole = CGRect(origin: .zero, size: size)
        let gradient = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: 0), "inputPoint1": CIVector(x: 900, y: 1200),
            "inputColor0": CIColor.gray, "inputColor1": CIColor.white])!.outputImage!
        let noise = CIFilter(name: "CIRandomGenerator")!.outputImage!
        let flat = CIImage(color: CIColor(red: 0.8, green: 0.8, blue: 0.78))
        for picture in [gradient, noise, flat] {
            let image = try #require(CIContext().createCGImage(picture, from: whole))
            #expect(await CoverDetector.detect(in: image) == nil)
            #expect(CoverDetector.detectLive(in: image) == nil)
        }
    }
}

@Suite(.serialized) struct ScannerSceneTests {
    @Test func findsMadeUpBooksOnManyTables() async throws {
        let covers = [
            ScannerScene.drawnCover(title: ["Quiet", "Rivers"], author: "Ada Marsh", paper: CGColor(gray: 0.95, alpha: 1), ink: CGColor(gray: 0.15, alpha: 1)),
            ScannerScene.drawnCover(title: ["Night", "Garden"], author: "Tom Hale", paper: CGColor(gray: 0.09, alpha: 1), ink: CGColor(red: 0.9, green: 0.8, blue: 0.4, alpha: 1)),
            ScannerScene.drawnCover(title: ["Seven", "Doors"], author: "Ines Bell", paper: CGColor(red: 0.8, green: 0.25, blue: 0.2, alpha: 1), ink: CGColor(gray: 1, alpha: 1))
        ]
        var right = 0, wrong = 0, all = 0
        for table in ScannerScene.Table.allCases {
            for (i, cover) in covers.enumerated() {
                let scene = ScannerScene.make(cover: cover, table: table, seed: UInt64(all + 1))
                all += 1
                guard let found = await CoverDetector.detect(in: scene.image) else { print("SCAN scene \(table) cover \(i): nothing"); continue }
                let error = found.quad.farthestCorner(from: scene.quad)
                if error <= 40 { right += 1 } else { wrong += 1; print("SCAN scene \(table) cover \(i): \(Int(error)) px out") }
            }
        }
        print("SCAN scenes: \(right) of \(all) right, \(wrong) wrong")
        #expect(Double(right) / Double(all) >= 0.8)
    }
}

@Suite struct ScannerGeometryTests {
    @Test func aspectComesBackFromATiltedView() throws {
        let cover = ScannerScene.drawnCover(title: ["A"], author: "B", paper: CGColor(gray: 1, alpha: 1), ink: CGColor(gray: 0, alpha: 1))
        for seed in 1...5 {
            let scene = ScannerScene.make(cover: cover, table: .grey, seed: UInt64(seed))
            let seen = try #require(SeenRectangle(scene.quad, in: ScannerScene.size))
            #expect(abs(seen.aspect - 580.0 / 900) < 0.002)
            #expect(seen.skew < 0.002)
        }
    }

    @Test func straighteningPutsEachCornerInItsPlace() throws {
        let context = ScannerScene.canvas(CGSize(width: 800, height: 800))
        let shape = Quad(CGPoint(x: 200, y: 150), CGPoint(x: 560, y: 190), CGPoint(x: 600, y: 700), CGPoint(x: 140, y: 660))
        context.setFillColor(CGColor(gray: 0, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: 800, height: 800))
        context.setFillColor(CGColor(gray: 1, alpha: 1)); context.addLines(between: shape.corners); context.closePath(); context.fillPath()
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); context.fill(CGRect(x: 200, y: 160, width: 60, height: 60))
        let flat = try #require(CoverStraightener.straighten(context.makeImage()!, shape, maxSide: 300))
        #expect(max(flat.width, flat.height) <= 300)
        let pixels = try #require(flat.dataProvider?.data as Data?)
        func pixel(_ x: Int, _ y: Int) -> [UInt8] { let i = y * flat.bytesPerRow + x * 4; return Array(pixels[i..<i + 3]) }
        let red = pixel(12, 12), white = pixel(flat.width - 8, flat.height - 8)
        #expect(red[0] > 200 && red[1] < 60)
        #expect(white.allSatisfy { $0 > 200 })
    }

    @Test(arguments: [CGSize(width: 402, height: 874), CGSize(width: 600, height: 400)]) func aspectFillGoesThereAndBack(view: CGSize) {
        let image = CGSize(width: 1440, height: 1920), fill = AspectFill(image: image, view: view)
        let point = CGPoint(x: 321, y: 1234), back = fill.toImage(fill.toView(point))
        #expect(abs(back.x - point.x) < 1e-6 && abs(back.y - point.y) < 1e-6)
        let middle = fill.toView(CGPoint(x: 720, y: 960))
        #expect(abs(middle.x - view.width / 2) < 1e-6 && abs(middle.y - view.height / 2) < 1e-6)
        let first = fill.toView(.zero), last = fill.toView(CGPoint(x: 1440, y: 1920))
        #expect(first.x <= 1e-6 && first.y <= 1e-6 && last.x >= view.width - 1e-6 && last.y >= view.height - 1e-6)
        #expect(abs(fill.scale - max(view.width / 1440, view.height / 1920)) < 1e-9)
    }

    @Test(arguments: [1, 3, 6, 8, 2, 5]) func loadsAnyWayUp(orientation: Int) throws {
        // Red marks the stored picture's top left; after loading it must be where the orientation says that corner goes.
        let context = ScannerScene.canvas(CGSize(width: 300, height: 200))
        context.setFillColor(CGColor(gray: 1, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: 300, height: 200))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: 60, height: 60))
        let data = NSMutableData()
        let file = try #require(CGImageDestinationCreateWithData(data, UTType.heic.identifier as CFString, 1, nil)
            ?? CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(file, context.makeImage()!, [kCGImagePropertyOrientation: orientation] as CFDictionary)
        #expect(CGImageDestinationFinalize(file))
        let image = try #require(ImageLoader.upright(data as Data))
        let isTurned = orientation >= 5
        #expect(image.width == (isTurned ? 200 : 300) && image.height == (isTurned ? 300 : 200))
        let corner: [Int: (right: Bool, low: Bool)] = [1: (false, false), 2: (true, false), 3: (true, true), 5: (false, false), 6: (true, false), 8: (false, true)]
        let place = try #require(corner[orientation])
        let check = ScannerScene.canvas(CGSize(width: image.width, height: image.height))
        check.translateBy(x: 0, y: CGFloat(image.height)); check.scaleBy(x: 1, y: -1)
        check.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let bytes = try #require(check.data).assumingMemoryBound(to: UInt8.self)
        let x = place.right ? image.width - 20 : 20, y = place.low ? image.height - 20 : 20
        #expect(bytes[y * check.bytesPerRow + x * 4 + 1] < 90)
    }

    @Test func bigPhotosAreShrunk() throws {
        let data = NSMutableData()
        let file = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(file, ScannerScene.canvas(CGSize(width: 3000, height: 4000)).makeImage()!, nil)
        CGImageDestinationFinalize(file)
        let image = try #require(ImageLoader.upright(data as Data))
        #expect(image.height == 2400 && image.width == 1800)
        #expect(ImageLoader.upright(Data("not a picture".utf8)) == nil)
    }
}

@Suite struct ScannerFreezeTests {
    static let frame = CGSize(width: 1440, height: 1920)

    /// A book-shaped cover in the middle of the frame, `width` across.
    static func cover(width: CGFloat = 700, shift: CGFloat = 0, confidence: Double = 0.9, hasText: Bool = true) -> DetectedCover {
        let height = width / 0.65
        return DetectedCover(quad: Quad(rect: CGRect(x: 720 - width / 2 + shift, y: 960 - height / 2, width: width, height: height)),
                             confidence: confidence, hasText: hasText)
    }

    /// Feeds ten looks a second and says when the gate fired.
    static func fires(_ covers: [DetectedCover?]) -> [Int] {
        var gate = FreezeGate()
        return covers.enumerated().compactMap { gate.observe($1, frame: frame, at: Double($0) * 0.1) ? $0 : nil }
    }

    @Test func freezesOnceWhenHeldStill() {
        #expect(Self.fires(Array(repeating: Self.cover(), count: 30)) == [5])
    }

    @Test func waitsWhileMoving() {
        #expect(Self.fires((0..<30).map { Self.cover(shift: CGFloat($0) * 12) }).isEmpty)
        #expect(Self.fires((0..<30).map { Self.cover(shift: $0 % 2 == 0 ? 60 : -60) }).isEmpty)
    }

    @Test func freezesAfterTheMovingStops() {
        let covers = (0..<30).map { Self.cover(shift: CGFloat(min($0, 10)) * 25) }
        let fired = Self.fires(covers)
        #expect(fired.count == 1 && fired[0] >= 13)
    }

    @Test func ignoresPoorCovers() {
        for poor in [Self.cover(width: 380), Self.cover(hasText: false), Self.cover(confidence: 0.3), Self.cover(shift: 400)] {
            #expect(Self.fires(Array(repeating: poor, count: 20)).isEmpty)
        }
        var square = Self.cover()
        square.quad = Quad(rect: CGRect(x: 200, y: 400, width: 1000, height: 1000))
        #expect(Self.fires(Array(repeating: square, count: 20)).isEmpty)
        #expect(Self.fires(Array(repeating: nil, count: 20)).isEmpty)
    }

    @Test func forgivesOneBadFrame() {
        var covers: [DetectedCover?] = Array(repeating: Self.cover(), count: 12)
        covers[3] = Self.cover(shift: 90)
        #expect(Self.fires(covers) == [5])
        covers[3] = nil
        #expect(Self.fires(covers) == [5])
        covers[4] = nil
        #expect(Self.fires(covers) == [9])
    }

    /// A real iPhone sends 60 frames a second, and the outline and the words flicker from one to the next.
    @Test(arguments: [15.0, 30, 60]) func freezesThroughFlickerAtAnySpeed(speed: Double) {
        var gate = FreezeGate()
        let fired = (0..<Int(speed * 2)).filter { step in
            let wobble = CGFloat(step % 3 - 1) * 5
            let cover = step % 5 == 2 ? nil : Self.cover(shift: wobble, hasText: step % 2 == 0)
            return gate.observe(cover, frame: Self.frame, at: Double(step) / speed)
        }
        #expect(fired.count == 1)
        #expect(fired.first.map { Double($0) / speed <= 0.75 } ?? false)
    }

    @Test func waitsWhileMovingAtFullSpeed() {
        var gate = FreezeGate()
        // Swept across, then waved from side to side.
        let swept = (0..<120).contains { gate.observe(Self.cover(shift: CGFloat($0) * 2.5 - 150), frame: Self.frame, at: Double($0) / 60) }
        #expect(!swept)
        gate.reset()
        let waved = (0..<240).contains { gate.observe(Self.cover(shift: 90 * CGFloat(sin(Double($0) / 60 * 2 * .pi))), frame: Self.frame, at: Double($0) / 60) }
        #expect(!waved)
    }

    @Test func looksAgainAfterAReset() {
        var gate = FreezeGate()
        for step in 0..<8 { _ = gate.observe(Self.cover(), frame: Self.frame, at: Double(step) * 0.1) }
        #expect(gate.hasFired)
        gate.reset()
        let again = (10..<20).filter { gate.observe(Self.cover(), frame: Self.frame, at: Double($0) * 0.1) }
        #expect(again == [15])
    }

    @Test func doesNotTrustALongGap() {
        var gate = FreezeGate()
        let fired = [0, 0.1, 0.2, 5].map { gate.observe(Self.cover(), frame: Self.frame, at: $0) }
        #expect(!fired.contains(true))
    }
}
