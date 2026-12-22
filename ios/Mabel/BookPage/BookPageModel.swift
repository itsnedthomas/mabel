import Foundation
import Observation
import UIKit

/// One open book: its facts, its summary as it's written, and the conversation about it.
@MainActor
@Observable
final class BookPageModel: Identifiable {
    enum Progress: Equatable {
        case waiting, writing, done
        case failed(MabelError)
    }

    struct Exchange: Identifiable, Equatable {
        let id = UUID()
        let question: String
        var answer = ""
        var sources: [Source] = []
        var progress = Progress.waiting
    }

    private(set) var facts: BookFacts
    /// The date and pages are on their way.
    private(set) var isFindingDetails = false
    /// The scan, or the picture kept on the shelf.
    let cover: UIImage
    private(set) var light: CoverLight
    /// The publisher's picture of the same cover, once it's found.
    private(set) var artwork: UIImage?
    private(set) var showsArtwork = false
    private(set) var summary: String
    private(set) var summaryProgress: Progress
    private(set) var exchanges: [Exchange]
    /// The book on the shelf, once it's been added.
    private(set) var book: Book?
    private(set) var couldNotSave = false

    @ObservationIgnored private let library: Library
    @ObservationIgnored private let service: any MabelService
    @ObservationIgnored private var summaryTask: Task<Void, Never>?
    @ObservationIgnored private var artworkTask: Task<Void, Never>?
    @ObservationIgnored private var detailsTask: Task<Void, Never>?
    @ObservationIgnored private var answerTask: Task<Void, Never>?

    /// A cover that was just recognised. Nothing is kept until `add()`.
    init(facts: BookFacts, cover: UIImage, library: Library, service: any MabelService) {
        self.facts = facts
        self.cover = cover
        self.library = library
        self.service = service
        light = CoverLight(cover: cover)
        summary = ""
        summaryProgress = .waiting
        exchanges = []
    }

    /// A book from the shelf.
    init(book: Book, library: Library, service: any MabelService) {
        self.book = book
        self.library = library
        self.service = service
        facts = book.facts
        cover = library.covers.image(book.coverFile, side: CoverStore.pageSide) ?? UIImage()
        light = book.light
        summary = book.summary
        summaryProgress = book.summary.isEmpty ? .waiting : .done
        exchanges = Self.exchanges(from: book.conversation)
    }

    var isInLibrary: Bool { book != nil }
    var isAnswering: Bool { exchanges.last.map { $0.progress == .waiting || $0.progress == .writing } ?? false }

    // MARK: Summary

    /// Fetches the summary unless it's here or on its way. Safe to call more than once.
    func start() {
        findDetails()
        findArtwork(facts.artwork ?? [])
        guard summaryTask == nil, summaryProgress == .waiting else { return }
        summaryTask = Task { await writeSummary() }
    }

    func retrySummary() {
        guard case .failed = summaryProgress else { return }
        summaryProgress = .waiting
        start()
    }

    var shownCover: UIImage { showsArtwork ? artwork ?? cover : cover }

    /// The page calls this once the scanned cover has landed, inside the animation that dissolves one into the other.
    func showArtwork() {
        guard let artwork, !showsArtwork else { return }
        showsArtwork = true
        light = CoverLight(cover: artwork)
    }

    private func findArtwork(_ addresses: [String]) {
        guard artwork == nil, artworkTask == nil, !addresses.isEmpty, let scan = cover.cgImage else { return }
        artworkTask = Task {
            defer { artworkTask = nil }
            guard let found = await Artwork.find(for: scan, among: addresses), !Task.isCancelled else { return }
            artwork = found
            if let book { save { try library.setCover(found, light: CoverLight(cover: found), of: book) } }
        }
    }

    /// A scan opens its page before the date and pages are known. Without them the tiles simply aren't shown.
    private func findDetails() {
        guard detailsTask == nil, facts.releaseDate == nil, facts.pages == nil else { return }
        isFindingDetails = true
        detailsTask = Task {
            let found = try? await service.details(of: facts)
            guard !Task.isCancelled else { return }
            if let found {
                facts.releaseDate = found.releaseDate
                facts.pages = found.pages
                if let book { save { try library.setDetails(found, of: book) } }
                await artworkTask?.value
                findArtwork(found.artwork ?? [])
            }
            isFindingDetails = false
        }
    }

    private func writeSummary() async {
        defer { summaryTask = nil }
        do {
            var text = ""
            for try await event in service.summary(of: facts) {
                guard case .delta(let piece) = event else { continue }
                text += piece
                summary = text
                summaryProgress = .writing
            }
            try Task.checkCancellation()
            guard !text.isEmpty else { throw MabelError.unavailable }
            summaryProgress = .done
            if let book { save { try library.setSummary(text, of: book) } }
        } catch {
            summary = ""
            summaryProgress = Self.failure(error).map(Progress.failed) ?? .waiting
        }
    }

    // MARK: Questions

    func ask(_ question: String) {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !isAnswering else { return }
        exchanges.append(Exchange(question: question))
        if let book { save { try library.append(.user, question, to: book) } }
        answerLast()
    }

    func retryAnswer() {
        guard case .failed? = exchanges.last?.progress else { return }
        answerLast()
    }

    private func answerLast() {
        guard let exchange = exchanges.last else { return }
        update(exchange.id) { $0.progress = .waiting }
        let history = exchanges.dropLast().filter { $0.progress == .done }.flatMap {
            [Turn(role: .user, text: $0.question), Turn(role: .assistant, text: $0.answer)]
        }
        answerTask = Task { await writeAnswer(to: exchange.question, id: exchange.id, history: history) }
    }

    private func writeAnswer(to question: String, id: Exchange.ID, history: [Turn]) async {
        defer { answerTask = nil }
        do {
            var text = "", sources: [Source] = []
            for try await event in service.ask(question, about: facts, history: history) {
                switch event {
                case .delta(let piece):
                    text += piece
                    update(id) { $0.answer = text; $0.progress = .writing }
                case .done(let found):
                    sources = found
                }
            }
            try Task.checkCancellation()
            guard !text.isEmpty else { throw MabelError.unavailable }
            update(id) { $0.sources = sources; $0.progress = .done }
            if let book { save { try library.append(.assistant, text, sources: sources, to: book) } }
        } catch {
            update(id) { $0.answer = ""; $0.progress = .failed(Self.failure(error) ?? .unavailable) }
        }
    }

    private func update(_ id: Exchange.ID, _ change: (inout Exchange) -> Void) {
        guard let index = exchanges.firstIndex(where: { $0.id == id }) else { return }
        change(&exchanges[index])
    }

    // MARK: Library

    /// Puts the book on the shelf, with whatever has been asked and answered so far.
    func add() {
        guard book == nil else { return }
        save {
            let book = try library.add(facts, cover: artwork ?? cover, light: artwork.map(CoverLight.init) ?? light, summary: summaryProgress == .done ? summary : "")
            self.book = book
            library.keep(self, for: book)
            for exchange in exchanges {
                try library.append(.user, exchange.question, to: book)
                if exchange.progress == .done { try library.append(.assistant, exchange.answer, sources: exchange.sources, to: book) }
            }
        }
    }

    /// Call when the page closes. A book that wasn't added stops here; a saved one finishes what it was writing.
    func close() {
        guard book == nil else { return }
        stop()
    }

    func bookWasRemoved() {
        book = nil
        stop()
    }

    func dismissSaveProblem() { couldNotSave = false }

    private func stop() {
        summaryTask?.cancel()
        detailsTask?.cancel()
        artworkTask?.cancel()
        answerTask?.cancel()
    }

    private func save(_ change: () throws -> Void) {
        do { try change() } catch { couldNotSave = true }
    }

    // MARK: Helpers

    /// Nil when it was only cancelled.
    private static func failure(_ error: Error) -> MabelError? {
        error is CancellationError ? nil : error as? MabelError ?? .unavailable
    }

    /// A question saved without its answer comes back ready to try again.
    private static func exchanges(from messages: [ChatMessage]) -> [Exchange] {
        messages.reduce(into: []) { exchanges, message in
            if message.role == .user {
                exchanges.append(Exchange(question: message.text, progress: .failed(.unavailable)))
            } else if !exchanges.isEmpty {
                let last = exchanges.count - 1
                exchanges[last].answer = message.text
                exchanges[last].sources = message.sources
                exchanges[last].progress = .done
            }
        }
    }
}

extension MabelError {
    /// What the page says beside Try Again.
    func message(_ what: String) -> String {
        switch self {
        case .offline: "You\u{2019}re offline."
        case .rateLimited: "Too many questions just now. Give it a minute."
        case .unavailable: "Couldn\u{2019}t \(what)."
        case .notSetUp: "Mabel isn\u{2019}t set up yet."
        }
    }
}
