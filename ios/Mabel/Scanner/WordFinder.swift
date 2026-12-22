import CoreGraphics
import Vision

/// The words in a picture: where they are and which way up.
struct WordFinder {
    struct Words: Sendable {
        /// Outlines in the picture's pixels, each starting from the word's own top left.
        var outlines: [Quad] = []
        var letters: [Int] = []
    }

    static func words(in image: CGImage, fast: Bool, region: CGRect? = nil) -> Words {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = fast ? .fast : .accurate
        request.usesLanguageCorrection = false
        let size = CGSize(width: image.width, height: image.height)
        if let region {
            let box = CGRect(x: region.minX / size.width, y: 1 - region.maxY / size.height,
                             width: region.width / size.width, height: region.height / size.height)
                .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            if box.isNull || box.isEmpty { return Words() }
            request.regionOfInterest = box
        }
        try? VNImageRequestHandler(cgImage: image).perform([request])
        var words = Words()
        let area = request.regionOfInterest
        for observation in request.results ?? [] {
            guard let text = observation.topCandidates(1).first, text.confidence > 0.2 else { continue }
            let letters = text.string.filter(\.isLetter).count
            guard letters >= 2 else { continue }
            func pixel(_ p: CGPoint) -> CGPoint {
                CGPoint(x: (area.minX + p.x * area.width) * size.width, y: (1 - (area.minY + p.y * area.height)) * size.height)
            }
            words.outlines.append(Quad(pixel(observation.topLeft), pixel(observation.topRight),
                                       pixel(observation.bottomRight), pixel(observation.bottomLeft)))
            words.letters.append(letters)
        }
        return words
    }
}

extension WordFinder.Words {
    /// Three letters is a word; fewer is as likely a keyboard or a smudge.
    static let leastLetters = 4

    func areOn(_ quad: Quad) -> Bool {
        zip(outlines, letters).filter { quad.contains($0.0.centre) }.map(\.1).reduce(0, +) >= Self.leastLetters
    }

    /// The way the words on this quad read, as a unit vector, or nil if they don't agree.
    func reading(on quad: Quad) -> CGVector? {
        var x: CGFloat = 0, y: CGFloat = 0, all: CGFloat = 0
        for (word, count) in zip(outlines, letters) where quad.contains(word.centre) {
            let run = CGVector(dx: word.topRight.x - word.topLeft.x, dy: word.topRight.y - word.topLeft.y)
            let length = max(hypot(run.dx, run.dy), 1), weight = CGFloat(count)
            x += run.dx / length * weight; y += run.dy / length * weight; all += weight
        }
        let agreed = hypot(x, y)
        guard all >= CGFloat(Self.leastLetters), agreed > 0.7 * all else { return nil }
        return CGVector(dx: x / agreed, dy: y / agreed)
    }
}

extension Quad {
    var centre: CGPoint { CGPoint(x: corners.map(\.x).reduce(0, +) / 4, y: corners.map(\.y).reduce(0, +) / 4) }
}
