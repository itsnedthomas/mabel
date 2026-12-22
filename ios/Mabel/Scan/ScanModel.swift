import SwiftUI
import UIKit

/// One scan, from the frozen frame to a named book.
@MainActor @Observable
final class ScanModel {
    /// The exact frame that was frozen, and its cover pulled flat.
    struct Found {
        let image: CGImage
        let quad: Quad
        /// A small blurred copy, so nothing full size is blurred while it moves.
        let soft: CGImage?
        let flat: UIImage
        let fromLibrary: Bool
    }

    enum Trouble: Equatable {
        case noCover, offline, notSetUp, unavailable

        var line: String {
            switch self {
            case .noCover: "I can’t see a cover in that photo"
            case .offline: "You’re offline"
            case .notSetUp: "Mabel isn’t set up yet"
            case .unavailable: "Something went wrong"
            }
        }
        /// Another try with the same cover only helps when the cover was fine.
        var canRetry: Bool { self != .noCover && self != .notSetUp }
    }

    private(set) var found: Found?
    private(set) var trouble: Trouble?
    /// A picked photo, shown while its cover is looked for and behind the message if there isn't one.
    private(set) var photo: CGImage?
    private(set) var soft: CGImage?
    /// 0 with the cover as it lay, 1 once it is flat.
    var flatness: CGFloat = 0
    var dimmed = false

    var onNamed: ((Identification, Found) -> Void)?

    private let service: any MabelService
    private var work: Task<Void, Never>?

    init(service: any MabelService) { self.service = service }

    func begin(_ image: CGImage, _ quad: Quad, fromLibrary: Bool) {
        guard found == nil, let flat = CoverStraightener.straighten(image, quad) else { return }
        found = Found(image: image, quad: quad, soft: soft ?? Softened.copy(of: image), flat: UIImage(cgImage: flat), fromLibrary: fromLibrary)
        photo = nil
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.easeOut(duration: 0.3)) { dimmed = true }
        identify(after: .milliseconds(1100))
    }

    func warmUp() { Task { await service.warmUp() } }

    func pick(_ data: Data) async {
        reset()
        guard let image = ImageLoader.upright(data) else { trouble = .noCover; return }
        soft = Softened.copy(of: image)
        photo = image
        let cover = await CoverDetector.detect(in: image)
        // Closed, or another photo picked, while looking.
        guard photo === image else { return }
        if let cover { begin(image, cover.quad, fromLibrary: true) }
        if found == nil { trouble = .noCover }
    }

    func retry() {
        trouble = nil
        identify(after: .zero)
    }

    func reset() {
        work?.cancel()
        found = nil; trouble = nil; photo = nil; soft = nil; flatness = 0; dimmed = false
    }

    /// The shine gets a moment on the tilted cover, then the cover flattens while the answer is still on its way.
    private func identify(after pause: Duration) {
        guard let found else { return }
        work?.cancel()
        work = Task {
            async let answer = Result { try await self.ask(found.flat) }
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(duration: 0.7, bounce: 0.12)) { flatness = 1 }
            try? await Task.sleep(for: .milliseconds(650))
            let result = await answer
            guard !Task.isCancelled else { return }
            switch result {
            case .success(let named): onNamed?(named, found)
            case .failure(let error): trouble = Self.trouble(error)
            }
        }
    }

    private func ask(_ flat: UIImage) async throws -> Identification {
        guard let jpeg = Self.jpeg(flat) else { throw MabelError.unavailable }
        return try await service.identify(cover: jpeg)
    }

    private static func trouble(_ error: any Error) -> Trouble {
        switch error as? MabelError {
        case .offline: .offline
        case .notSetUp: .notSetUp
        default: .unavailable
        }
    }

    /// The contract asks for 1200 px or less on the longest side. 900 still reads small print, and goes up a weak signal quickly.
    static func jpeg(_ image: UIImage, longest: CGFloat = 900) -> Data? {
        let size = image.size, scale = min(1, longest / max(size.width, size.height))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        return UIGraphicsImageRenderer(size: target, format: format)
            .jpegData(withCompressionQuality: 0.7) { _ in image.draw(in: CGRect(origin: .zero, size: target)) }
    }
}

private extension Result where Failure == any Error {
    init(_ body: () async throws -> Success) async {
        do { self = .success(try await body()) } catch { self = .failure(error) }
    }
}
