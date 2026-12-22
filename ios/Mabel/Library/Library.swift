import Foundation
import Observation
import SwiftData
import UIKit

/// The books on this phone. Everything that adds, finds or removes one goes through here.
@MainActor
@Observable
final class Library {
    /// Newest first.
    private(set) var books: [Book] = []
    let covers: CoverStore

    /// Held because a context doesn't keep its container alive, and traps without it.
    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let context: ModelContext
    /// Pages still writing a summary or an answer, so reopening a book finds its page as it was left.
    @ObservationIgnored private var openPages: [UUID: OpenPage] = [:]

    init(container: ModelContainer, covers: CoverStore) {
        self.container = container
        context = container.mainContext
        context.autosaveEnabled = false
        self.covers = covers
        refresh()
    }

    /// The real library, in Application Support.
    static func onThisPhone() throws -> Library {
        try open(in: .applicationSupportDirectory.appending(path: "Library"))
    }

    static func open(in folder: URL) throws -> Library {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = ModelConfiguration(url: folder.appending(path: "Books.store"), cloudKitDatabase: .none)
        let container = try ModelContainer(for: Book.self, ChatMessage.self, configurations: store)
        return Library(container: container, covers: try CoverStore(folder: folder.appending(path: "Covers")))
    }

    /// Nothing is kept. For previews, tests and sample screens.
    static func inMemory() throws -> Library {
        let store = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Book.self, ChatMessage.self, configurations: store)
        return Library(container: container, covers: try CoverStore(folder: .temporaryDirectory.appending(path: UUID().uuidString)))
    }

    // MARK: Finding

    func book(matching facts: BookFacts) -> Book? {
        books.first { BookMatch.same($0.facts, facts) }
    }

    var figures: ReadingFigures { ReadingFigures(pages: books.map(\.pages)) }

    // MARK: Changing

    /// Adds the book, or returns the copy already here.
    @discardableResult
    func add(_ facts: BookFacts, cover: UIImage, light: CoverLight? = nil, summary: String = "", addedAt: Date = .now) throws -> Book {
        if let book = book(matching: facts) { return book }
        let file = try covers.save(cover)
        let shape = cover.size.height > 0 ? cover.size.width / cover.size.height : 0.65
        let book = Book(facts: facts, summary: summary, coverFile: file, coverShape: shape,
                        light: light ?? CoverLight(cover: cover), addedAt: addedAt)
        context.insert(book)
        do {
            try commit()
        } catch {
            covers.remove(file)
            throw error
        }
        return book
    }

    func setSummary(_ summary: String, of book: Book) throws {
        book.summary = summary
        try commit()
    }

    /// Swaps the scan for the publisher's picture.
    func setCover(_ cover: UIImage, light: CoverLight, of book: Book) throws {
        let old = book.coverFile, file = try covers.save(cover)
        book.coverFile = file
        book.coverShape = cover.size.width / max(cover.size.height, 1)
        book.light = light
        do { try commit() } catch { covers.remove(file); throw error }
        covers.remove(old)
    }

    func setDetails(_ details: BookDetails, of book: Book) throws {
        book.releaseDate = details.releaseDate
        book.pages = details.pages
        try commit()
    }

    func append(_ role: Turn.Role, _ text: String, sources: [Source] = [], to book: Book) throws {
        let message = ChatMessage(role: role, text: text, sources: sources, order: (book.messages.map(\.order).max() ?? -1) + 1)
        context.insert(message)
        message.book = book
        try commit()
    }

    func remove(_ book: Book) throws {
        try remove([book])
    }

    func removeAll() throws {
        try remove(books)
    }

    private func remove(_ gone: [Book]) throws {
        let files = gone.map(\.coverFile), ids = gone.map(\.id)
        gone.forEach(context.delete)
        try commit()
        // Only once the books are really gone, so a failed save never leaves one without its cover.
        files.forEach(covers.remove)
        for id in ids {
            openPages[id]?.page?.bookWasRemoved()
            openPages[id] = nil
        }
    }

    private func commit() throws {
        do {
            try context.save()
        } catch {
            context.rollback()
            refresh()
            throw error
        }
        refresh()
    }

    private func refresh() {
        let newestFirst = FetchDescriptor<Book>(sortBy: [SortDescriptor(\.addedAt, order: .reverse)])
        books = (try? context.fetch(newestFirst)) ?? []
    }

    // MARK: Pages

    /// The page for a book on the shelf.
    func page(for book: Book, service: any MabelService) -> BookPageModel {
        if let page = openPages[book.id]?.page { return page }
        let page = BookPageModel(book: book, library: self, service: service)
        keep(page, for: book)
        return page
    }

    /// The page for a cover that was just recognised. A book already here opens its saved page.
    func page(for facts: BookFacts, cover: UIImage, service: any MabelService) -> BookPageModel {
        if let book = book(matching: facts) { return page(for: book, service: service) }
        return BookPageModel(facts: facts, cover: cover, library: self, service: service)
    }

    func keep(_ page: BookPageModel, for book: Book) {
        openPages[book.id] = OpenPage(page: page)
    }

    private struct OpenPage { weak var page: BookPageModel? }
}
