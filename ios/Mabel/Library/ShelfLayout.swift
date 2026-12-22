import CoreGraphics

/// How big a book stands on the shelf, on a 402 point wide screen.
enum ShelfLayout {
    static let width: CGFloat = 402
    static let across = 3
    static let fewestLedges = 3
    /// From one ledge to the next.
    static let pitch: CGFloat = 232
    static let ledge: CGFloat = 11
    static let tallest: CGFloat = 171

    /// Real books that are narrow for their height are pocket paperbacks, and shorter too. Wide ones are the big formats.
    static func size(shape: Double) -> CGSize {
        let shape = max(0.3, CGFloat(shape))
        let height = min(169, max(138, 155 + (shape - 0.6465) * 333))
        let width = min(106, height * shape)
        return CGSize(width: width, height: width / shape)
    }

    static func rows<Item>(_ items: [Item]) -> [[Item]] {
        let filled = stride(from: 0, to: items.count, by: across).map { Array(items[$0..<min($0 + across, items.count)]) }
        return filled + Array(repeating: [], count: max(0, fewestLedges - filled.count))
    }
}
