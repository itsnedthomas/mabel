import Foundation

/// Answers with the mockups' own words, in small pieces, for previews, tests and sample screens.
struct SampleService: MabelService {
    /// The wait before each piece.
    var pace: Duration = .milliseconds(35)
    /// Set to see how the screens cope when something goes wrong.
    var failure: MabelError?
    /// Never answers, so the loading state stays up.
    var stalls = false

    static let book = BookFacts(title: "Atomic Habits", author: "James Clear", releaseDate: "2018-10-18", pages: 320,
                                description: "An easy and proven way to build good habits and break bad ones.")

    static let summary = """
    Tiny habits, repeated daily, add up to big results. James Clear shows how to build good ones and drop bad ones by \
    changing your surroundings, not by relying on willpower.

    - Getting 1% better each day compounds.
    - Systems matter more than goals.
    - Make good habits obvious, attractive, easy and satisfying.
    - Decide who you want to be, then prove it with small wins.
    """

    static let ruleQuestion = "What\u{2019}s the two-minute rule?"
    static let ruleAnswer = """
    When you start a new habit, make it take less than two minutes. Shrink it until it\u{2019}s easy to do:

    - \u{201C}Read before bed\u{201D} becomes \u{201C}read one page\u{201D}.
    - \u{201C}Run three miles\u{201D} becomes \u{201C}tie my shoes\u{201D}.

    Once starting feels automatic, do a little more.
    """

    static let salesQuestion = "How many copies has it sold?"
    static let salesAnswer = "Over 30 million worldwide, and it\u{2019}s been translated into more than 60 languages."
    static let salesSources = [Source(title: "Atomic Habits", url: "https://jamesclear.com/atomic-habits")]

    func identify(cover: Data) async throws -> Identification {
        try await Task.sleep(for: pace * 10)
        if let failure { throw failure }
        return .recognised(Self.book)
    }

    func warmUp() async {}

    func details(of book: BookFacts) async throws -> BookDetails {
        try await Task.sleep(for: pace * 10)
        if let failure { throw failure }
        return BookDetails(releaseDate: Self.book.releaseDate, pages: Self.book.pages)
    }

    func summary(of book: BookFacts) -> AsyncThrowingStream<StreamEvent, Error> {
        stream(Self.summary, sources: [])
    }

    func ask(_ question: String, about book: BookFacts, history: [Turn]) -> AsyncThrowingStream<StreamEvent, Error> {
        question.localizedCaseInsensitiveContains("sold")
            ? stream(Self.salesAnswer, sources: Self.salesSources)
            : stream(Self.ruleAnswer, sources: [])
    }

    static let reader = """
    You\u{2019}re drawn to people who build something from nothing, and to the stubborn thinking behind it. Money, habits \
    and big decisions all interest you, especially when the lesson comes from someone who learnt it the hard way.
    """

    static let namedReader = """
    {name} is drawn to people who build something from nothing, and to the stubborn thinking behind it. Money, habits and \
    big decisions are all of interest, especially when the lesson comes from someone who learnt it the hard way.
    """

    func reader(of books: [BookFacts], named: Bool) -> AsyncThrowingStream<StreamEvent, Error> {
        stream(named ? Self.namedReader : Self.reader, sources: [])
    }

    private func stream(_ text: String, sources: [Source]) -> AsyncThrowingStream<StreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let work = Task {
                do {
                    try await Task.sleep(for: stalls ? .seconds(3600) : pace * 12)
                    if let failure { throw failure }
                    var rest = Substring(text)
                    while !rest.isEmpty {
                        continuation.yield(.delta(String(rest.prefix(7))))
                        rest = rest.dropFirst(7)
                        try await Task.sleep(for: pace)
                    }
                    continuation.yield(.done(sources))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }
}
