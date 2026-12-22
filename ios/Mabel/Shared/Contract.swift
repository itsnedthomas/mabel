import Foundation

/// The shapes in docs/contract.md. Change both together.
struct BookFacts: Codable, Equatable, Sendable {
    var title: String
    var author: String
    /// YYYY-MM-DD, YYYY-MM or YYYY.
    var releaseDate: String?
    var pages: Int?
    var description: String?
    /// Pictures of this book's covers, whichever the edition. Only used once, to replace the scan.
    var artwork: [String]?
}

struct BookDetails: Codable, Equatable, Sendable {
    var releaseDate: String?
    var pages: Int?
    /// More covers, for when none of the first ones matched.
    var artwork: [String]?
}

enum Identification: Equatable, Sendable {
    enum Reason: String, Codable, Sendable { case notABook = "not_a_book", unsure, noMatch = "no_match" }
    case recognised(BookFacts)
    case unrecognised(Reason)
}

struct Source: Codable, Equatable, Hashable, Sendable {
    var title: String
    var url: String
}

struct Turn: Codable, Equatable, Sendable {
    enum Role: String, Codable, Sendable { case user, assistant }
    var role: Role
    var text: String
}

enum StreamEvent: Equatable, Sendable {
    case delta(String)
    case done([Source])
}

enum MabelError: Error, Equatable, Sendable {
    case offline, rateLimited, unavailable, notSetUp
}

/// What the screens need from the server. The live one talks to Vercel; the sample one is for previews and tests.
protocol MabelService: Sendable {
    /// Gets the server ready while someone is still pointing the camera, so the scan doesn't wait for it to wake.
    func warmUp() async
    /// Answers as soon as the book is known to be real. The date and pages may be missing: `details` finds them.
    func identify(cover: Data) async throws -> Identification
    func details(of book: BookFacts) async throws -> BookDetails
    func summary(of book: BookFacts) -> AsyncThrowingStream<StreamEvent, Error>
    func ask(_ question: String, about book: BookFacts, history: [Turn]) -> AsyncThrowingStream<StreamEvent, Error>
    /// What someone likes to read. Only titles and authors are sent. With `named`, the text says {name} where their name goes.
    func reader(of books: [BookFacts], named: Bool) -> AsyncThrowingStream<StreamEvent, Error>
}
