import Foundation

/// Decides whether two sets of facts are the same book, whatever the case, punctuation or subtitle.
enum BookMatch {
    static func same(_ a: BookFacts, _ b: BookFacts) -> Bool {
        let (titleA, subtitleA) = split(a.title), (titleB, subtitleB) = split(b.title)
        guard !titleA.isEmpty, titleA == titleB, sameAuthor(a.author, b.author) else { return false }
        // Two different subtitles can be two books in a series, so they need something else in common.
        guard !subtitleA.isEmpty, !subtitleB.isEmpty, subtitleA != subtitleB else { return true }
        return a.releaseDate != nil && a.releaseDate == b.releaseDate
    }

    private static func split(_ title: String) -> (title: String, subtitle: String) {
        let breaks = [":", ";", " - ", " – ", " — ", "("].compactMap { title.range(of: $0) }
        guard let first = breaks.min(by: { $0.lowerBound < $1.lowerBound }), first.lowerBound > title.startIndex else {
            return (words(title).joined(separator: " "), "")
        }
        return (words(String(title[..<first.lowerBound])).joined(separator: " "),
                words(String(title[first.upperBound...])).joined(separator: " "))
    }

    /// "Peter Thiel" and "Peter Thiel with Blake Masters" are the same author, and so is a missing one.
    private static func sameAuthor(_ a: String, _ b: String) -> Bool {
        let joining: Set = ["and", "with", "by"]
        let a = Set(words(a)).subtracting(joining), b = Set(words(b)).subtracting(joining)
        return a.isSubset(of: b) || b.isSubset(of: a)
    }

    private static func words(_ text: String) -> [String] {
        let plain = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_GB"))
            .replacingOccurrences(of: "&", with: " and ")
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "\u{2019}", with: "")
        let parts = plain.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        // "J. K." and "JK" are the same initials.
        return parts.reduce(into: [(text: String, initials: Bool)]()) { words, part in
            let initial = part.count == 1 && part.first?.isLetter == true
            if initial, let last = words.last, last.initials {
                words[words.count - 1].text += part
            } else {
                words.append((part, initial))
            }
        }.map(\.text)
    }
}
