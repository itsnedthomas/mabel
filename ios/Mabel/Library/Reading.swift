import Foundation

enum ReadingTime {
    static let wordsAPage = 250
    /// An average adult's silent reading speed.
    static let wordsAMinute = 238

    static func minutes(pages: Int) -> Double {
        Double(pages * wordsAPage) / Double(wordsAMinute)
    }

    /// To the nearest half hour, as "5½ hours", or in minutes when it's under an hour.
    static func text(pages: Int) -> String {
        let minutes = minutes(pages: pages)
        let whole = max(1, Int(minutes.rounded()))
        if whole < 60 { return whole == 1 ? "1 minute" : "\(whole) minutes" }
        let halves = Int((minutes / 30).rounded())
        let hours = halves / 2
        if halves.isMultiple(of: 2) { return hours == 1 ? "1 hour" : "\(hours) hours" }
        return "\(hours)½ hours"
    }
}

/// The three figures on the profile. Books with no page count still count as books.
struct ReadingFigures: Equatable, Sendable {
    var books: Int
    var pages: Int

    init(pages counts: [Int?]) {
        books = counts.count
        pages = counts.compactMap { $0 }.reduce(0, +)
    }

    var hours: Int {
        Int((ReadingTime.minutes(pages: pages) / 60).rounded())
    }
}

enum ReleaseDate {
    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// "Oct 2018", or "2018" when that's all that's known.
    static func text(_ date: String?) -> String? {
        guard let parts = date?.split(separator: "-"), let year = parts.first, year.count == 4, Int(year) != nil else { return nil }
        guard parts.count > 1, let month = Int(parts[1]), months.indices.contains(month - 1) else { return String(year) }
        return "\(months[month - 1]) \(year)"
    }
}
