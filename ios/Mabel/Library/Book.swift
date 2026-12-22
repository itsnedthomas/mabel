import Foundation
import SwiftData

@Model
final class Book {
    @Attribute(.unique) var id: UUID
    var title: String
    var author: String
    /// YYYY-MM-DD, YYYY-MM or YYYY, as the server sent it.
    var releaseDate: String?
    var pages: Int?
    /// The catalogue's own description. Never shown, only passed back with questions.
    var catalogueDescription: String?
    /// Empty until the summary has arrived whole.
    var summary: String
    var addedAt: Date
    var coverFile: String
    /// Width over height, kept so the shelf can lay out before any image is read.
    var coverShape: Double
    var light: CoverLight
    @Relationship(deleteRule: .cascade, inverse: \ChatMessage.book) var messages: [ChatMessage]

    init(facts: BookFacts, summary: String, coverFile: String, coverShape: Double, light: CoverLight, addedAt: Date = .now) {
        id = UUID()
        title = facts.title
        author = facts.author
        releaseDate = facts.releaseDate
        pages = facts.pages
        catalogueDescription = facts.description
        self.summary = summary
        self.addedAt = addedAt
        self.coverFile = coverFile
        self.coverShape = coverShape
        self.light = light
        messages = []
    }

    var facts: BookFacts {
        BookFacts(title: title, author: author, releaseDate: releaseDate, pages: pages, description: catalogueDescription)
    }

    var conversation: [ChatMessage] { messages.sorted { $0.order < $1.order } }
}

@Model
final class ChatMessage {
    var role: Turn.Role
    var text: String
    var sources: [Source]
    var order: Int
    var book: Book?

    init(role: Turn.Role, text: String, sources: [Source] = [], order: Int) {
        self.role = role
        self.text = text
        self.sources = sources
        self.order = order
    }
}
