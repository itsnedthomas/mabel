import SwiftUI

/// A few lines about what someone likes to read, written from their shelf and rewritten when the shelf changes.
@MainActor @Observable
final class ReaderNote {
    enum Progress: Equatable { case still, writing, failed(MabelError) }

    /// As Claude wrote it, with {name} where the reader's name goes.
    private(set) var text: String
    private(set) var progress = Progress.still

    private let profile: Profile
    private let library: Library
    private let service: any MabelService

    init(profile: Profile, library: Library, service: any MabelService) {
        self.profile = profile
        self.library = library
        self.service = service
        text = profile.note
    }

    var isNamed: Bool { Self.firstName(profile.name) != nil }
    /// The words to show. The name is put in here, on the phone.
    var words: String { Self.words(text, name: profile.name) }

    static func words(_ text: String, name: String) -> String {
        // While it's still arriving, the last piece can stop partway through {name}.
        let whole = text.replacing(/\{[a-z]*$/, with: "")
        return whole.replacingOccurrences(of: "{name}", with: firstName(name) ?? "This reader")
    }

    private static func firstName(_ name: String) -> String? { name.split(whereSeparator: \.isWhitespace).first.map(String.init) }

    /// The same shelf in any order is the same reader, so it isn't asked about twice. The first line changes when the way it's written does.
    static func shelf(_ books: [BookFacts], named: Bool) -> String { (named ? "v2 named\n" : "v2\n") + books.map { "\($0.title)|\($0.author)" }.sorted().joined(separator: "\n") }

    func refresh() async {
        let books = library.books.map { BookFacts(title: $0.title, author: $0.author) }, named = isNamed, shelf = Self.shelf(books, named: named)
        guard !books.isEmpty else { return keep("", for: "") }
        guard shelf != profile.noteShelf || text.isEmpty else { return }
        // An older note stays up until the new one is whole.
        let hadNote = !text.isEmpty
        var written = ""
        progress = .writing
        do {
            for try await event in service.reader(of: Array(books.prefix(60)), named: named) {
                guard case .delta(let more) = event else { continue }
                written += more
                if !hadNote { text = written }
            }
            try Task.checkCancellation()
            keep(written.trimmingCharacters(in: .whitespacesAndNewlines), for: shelf)
        } catch {
            if !hadNote { text = "" }
            progress = error is CancellationError || hadNote ? .still : .failed(error as? MabelError ?? .unavailable)
        }
    }

    private func keep(_ note: String, for shelf: String) {
        text = note
        profile.keep(note: note, for: shelf)
        progress = .still
    }
}

struct ReaderNoteView: View {
    let note: ReaderNote
    let hasBooks: Bool

    var body: some View {
        ZStack(alignment: .top) {
            if !hasBooks {
                Text("Add a few books and Mabel will describe what you like to read.").foregroundStyle(Theme.Colour.muted).transition(.opacity)
            } else if case .failed(let error) = note.progress {
                TryAgain(message: error.message("describe your shelf"), alignment: .center) { Task { await note.refresh() } }.transition(.opacity)
            } else if note.text.isEmpty {
                WaitingLines.centred.transition(.opacity)
            } else {
                Text(verbatim: note.words).foregroundStyle(Theme.Colour.ink).contentTransition(.opacity).transition(.opacity)
            }
        }
        .font(Theme.Text.note)
        .lineSpacing(5)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .animation(.easeOut(duration: 0.25), value: note.text)
        .animation(.easeOut(duration: 0.25), value: note.progress)
        .task(id: [hasBooks, note.isNamed]) { await note.refresh() }
    }
}
