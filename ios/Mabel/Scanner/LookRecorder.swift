#if DEBUG
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Debug builds only, with `-record`: keeps the last few camera frames and what the finder made of them, to tune against a real phone.
/// Used only on the camera's queue.
final class LookRecorder {
    private let folder = URL.cachesDirectory.appending(path: "looks")
    private var log = "", lastSaved = -1.0, lastWrote = -1.0, number = 0

    init?() {
        if !ProcessInfo.processInfo.arguments.contains("-record") { return nil }
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func add(_ image: CGImage, _ cover: DetectedCover?, good: Bool, fired: Bool, took: Duration, at time: Double) {
        var saved = "-"
        if time - lastSaved > 0.7 || fired {
            lastSaved = time; number += 1; saved = "\(number % 40)"
            if let file = CGImageDestinationCreateWithURL(folder.appending(path: "\(number % 40).jpg") as CFURL, UTType.jpeg.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary); CGImageDestinationFinalize(file)
            }
        }
        let shape = cover.flatMap { SeenRectangle($0.quad, in: CGSize(width: image.width, height: image.height))?.aspect }
        let corners = cover?.quad.corners.map { "\(Int($0.x)),\(Int($0.y))" }.joined(separator: " ") ?? "none"
        log += "\(time) saved=\(saved) took=\(took) good=\(good) fired=\(fired) sure=\(cover?.confidence ?? 0) words=\(cover?.hasText ?? false) shape=\(shape ?? 0) corners=\(corners)\n"
        if time - lastWrote > 0.7 || fired { lastWrote = time; try? log.write(to: folder.appending(path: "looks.txt"), atomically: false, encoding: .utf8) }
    }
}
#endif
