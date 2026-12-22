import ImageIO
import UIKit

/// Cover pictures, kept as JPEG files beside the library.
final class CoverStore: Sendable {
    let folder: URL
    private let ready = ReadyImages()

    init(folder: URL) throws {
        self.folder = folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func save(_ image: UIImage) throws -> String {
        guard let data = image.jpegData(compressionQuality: 0.85) else { throw CocoaError(.fileWriteUnknown) }
        let name = UUID().uuidString + ".jpg"
        try data.write(to: folder.appending(path: name), options: .atomic)
        return name
    }

    func remove(_ name: String) {
        try? FileManager.default.removeItem(at: folder.appending(path: name))
        ready.forget(name)
    }

    func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: folder.appending(path: name).path)
    }

    /// The picture if it has already been read at this size.
    func ready(_ name: String, side: Int) -> UIImage? { ready[name, side] }

    /// Reads the picture no larger than it's needed. `side` is the longest side in pixels.
    func image(_ name: String, side: Int) -> UIImage? {
        if let image = ready[name, side] { return image }
        guard let image = UIImage.reduced(contentsOf: folder.appending(path: name), side: side) else { return nil }
        ready[name, side] = image
        return image
    }

    @concurrent func load(_ name: String, side: Int) async -> UIImage? { image(name, side: side) }
}

/// NSCache is safe across threads but doesn't say so to the compiler.
private final class ReadyImages: @unchecked Sendable {
    private let cache = NSCache<NSString, UIImage>()
    private static let sides = [CoverStore.shelfSide, CoverStore.pageSide]

    init() { cache.countLimit = 120 }

    subscript(name: String, side: Int) -> UIImage? {
        get { cache.object(forKey: "\(side)/\(name)" as NSString) }
        set { if let newValue { cache.setObject(newValue, forKey: "\(side)/\(name)" as NSString) } }
    }

    func forget(_ name: String) {
        for side in Self.sides { cache.removeObject(forKey: "\(side)/\(name)" as NSString) }
    }
}

extension CoverStore {
    /// Sharp at three pixels a point for the tallest cover on a shelf, and on a book's page.
    static let shelfSide = 560
    static let pageSide = 900
}

extension UIImage {
    static func reduced(contentsOf url: URL, side: Int) -> UIImage? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { reduced($0, side: side) }
    }

    static func reduced(from data: Data, side: Int) -> UIImage? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { reduced($0, side: side) }
    }

    private static func reduced(_ source: CGImageSource, side: Int) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: side
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }
}
