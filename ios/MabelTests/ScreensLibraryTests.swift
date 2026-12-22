import Testing
import UIKit
@testable import Mabel

@MainActor
struct ScreensLibraryTests {
    private let atomic = SampleService.book

    private func cover(_ colour: UIColor = .orange) -> UIImage { plainCover(colour) }

    private func files(_ library: Library) -> Int {
        (try? FileManager.default.contentsOfDirectory(atPath: library.covers.folder.path).count) ?? -1
    }

    @Test func findsABookAlreadyHere() throws {
        let library = try Library.inMemory()
        try library.add(atomic, cover: cover())
        for (title, author) in [("ATOMIC HABITS", "james clear"), ("Atomic Habits: Tiny Changes, Remarkable Results", "James Clear"), ("Atomic  Habits!", "Clear, James")] {
            #expect(library.book(matching: BookFacts(title: title, author: author)) != nil, "\(title), \(author)")
        }
        for (title, author) in [("Atomic Habits", "Someone Else"), ("Atomic", "James Clear"), ("The Atomic Habits Workbook", "James Clear")] {
            #expect(library.book(matching: BookFacts(title: title, author: author)) == nil, "\(title), \(author)")
        }
    }

    @Test func addingTwiceKeepsOne() throws {
        let library = try Library.inMemory()
        let first = try library.add(atomic, cover: cover())
        let second = try library.add(BookFacts(title: "atomic habits", author: "James Clear"), cover: cover())
        #expect(first.id == second.id)
        #expect(library.books.count == 1)
        #expect(files(library) == 1)
    }

    @Test func newestComesFirst() throws {
        let library = try Library.inMemory()
        try library.add(atomic, cover: cover(), addedAt: .init(timeIntervalSince1970: 1))
        try library.add(BookFacts(title: "Dune", author: "Frank Herbert"), cover: cover(), addedAt: .init(timeIntervalSince1970: 2))
        #expect(library.books.map(\.title) == ["Dune", "Atomic Habits"])
    }

    @Test func removingABookRemovesItsCover() throws {
        let library = try Library.inMemory()
        let book = try library.add(atomic, cover: cover())
        try library.add(BookFacts(title: "Dune", author: "Frank Herbert"), cover: cover())
        try library.append(.user, "Why?", to: book)
        #expect(files(library) == 2)
        try library.remove(book)
        #expect(files(library) == 1)
        #expect(library.books.map(\.title) == ["Dune"])
        try library.removeAll()
        #expect(files(library) == 0)
        #expect(library.books.isEmpty)
    }

    @Test func everythingIsThereAfterReopening() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let light: CoverLight
        do {
            let library = try Library.open(in: folder)
            let book = try library.add(atomic, cover: cover(), summary: SampleService.summary)
            try library.append(.user, SampleService.salesQuestion, to: book)
            try library.append(.assistant, SampleService.salesAnswer, sources: SampleService.salesSources, to: book)
            light = book.light
        }
        let library = try Library.open(in: folder)
        let book = try #require(library.books.first)
        #expect(book.facts == atomic)
        #expect(book.summary == SampleService.summary)
        #expect(book.light == light)
        #expect(book.conversation.map(\.role) == [.user, .assistant])
        #expect(book.conversation.last?.sources == SampleService.salesSources)
        #expect(library.covers.image(book.coverFile, side: 300) != nil)
    }
}

@MainActor
struct ScreensBookPageTests {
    private let service = SampleService(pace: .zero)

    private func wait(for condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(condition())
    }

    @Test func questionsAskedBeforeAddingAreKept() async throws {
        let library = try Library.inMemory()
        let page = library.page(for: SampleService.book, cover: plainCover(.orange), service: service)
        page.start()
        page.ask(SampleService.salesQuestion)
        try await wait { page.summaryProgress == .done && !page.isAnswering }
        #expect(library.books.isEmpty)
        page.add()
        let book = try #require(library.books.first)
        #expect(book.summary == page.summary)
        #expect(book.conversation.map(\.text) == [SampleService.salesQuestion, SampleService.salesAnswer])
        page.ask(SampleService.ruleQuestion)
        try await wait { !page.isAnswering }
        #expect(book.conversation.count == 4)
    }

    @Test func leavingWithoutAddingKeepsNothing() async throws {
        let library = try Library.inMemory()
        let page = library.page(for: SampleService.book, cover: plainCover(.orange), service: SampleService(pace: .milliseconds(20)))
        page.start()
        try await wait { page.summaryProgress == .writing }
        page.close()
        try await wait { page.summaryProgress == .waiting }
        #expect(library.books.isEmpty)
    }

    @Test func aBookAddedMidSummaryGetsAllOfIt() async throws {
        let library = try Library.inMemory()
        let page = library.page(for: SampleService.book, cover: plainCover(.orange), service: SampleService(pace: .milliseconds(5)))
        page.start()
        try await wait { page.summaryProgress == .writing }
        page.add()
        page.close()
        try await wait { page.summaryProgress == .done }
        #expect(library.books.first?.summary == page.summary)
    }

    @Test func failuresCanBeTriedAgain() async throws {
        let library = try Library.inMemory()
        let page = library.page(for: SampleService.book, cover: plainCover(.orange), service: SampleService(pace: .zero, failure: .offline))
        page.start()
        page.ask("Why?")
        try await wait { page.summaryProgress == .failed(.offline) && page.exchanges.last?.progress == .failed(.offline) }
        page.retrySummary()
        #expect(page.summaryProgress == .waiting)
        page.retryAnswer()
        #expect(page.exchanges.count == 1)
        #expect(page.isAnswering)
    }
}

struct ScreensCoverLightTests {
    private static let covers: [(String, UIColor)] = [
        ("black", .black), ("white", .white), ("grey", .gray), ("red", .red), ("yellow", .yellow), ("green", .green),
        ("blue", .blue), ("purple", .purple), ("brown", .brown), ("notebook", UIColor(red: 0.21, green: 0.33, blue: 0.3, alpha: 1))
    ]

    @Test func textAlwaysReads() {
        let ink = RGB(red: 0x14 / 255.0, green: 0x18 / 255.0, blue: 0x1F / 255.0)
        for (name, colour) in Self.covers {
            let light = CoverLight(cover: plainCover(colour))
            for shade in [CoverLight.Shade.top, .upper, .lower, .glow, .tint] {
                #expect(light.rgb(shade).contrast(with: ink) >= 4.5, "\(name) \(shade)")
            }
            #expect(light.rgb(.icon).contrast(with: light.rgb(.tint)) >= 4.5, "\(name) icon")
        }
        for hue in stride(from: 0.0, to: 360, by: 5) {
            let light = CoverLight(hue: hue, strength: 1)
            #expect(light.rgb(.top).contrast(with: ink) >= 4.5, "\(hue)")
            #expect(light.rgb(.icon).contrast(with: light.rgb(.tint)) >= 4.5, "\(hue) icon")
        }
    }

    @Test func takesTheCoversOwnColour() {
        let green = CoverLight(cover: plainCover(UIColor(red: 0.21, green: 0.33, blue: 0.3, alpha: 1)))
        #expect((150...200).contains(green.hue))
        #expect(green.strength > 0.1)
        #expect((240...290).contains(CoverLight(cover: plainCover(.blue)).hue))
        for colour in [UIColor.black, .white, .gray] { #expect(CoverLight(cover: plainCover(colour)).strength <= 0.3) }
    }
}

func plainCover(_ colour: UIColor) -> UIImage {
    UIGraphicsImageRenderer(size: CGSize(width: 60, height: 90)).image { context in
        colour.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 60, height: 90))
    }
}

@MainActor
struct PortraitTests {
    private func picture(_ size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.brown.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }

    @Test(arguments: [CGSize(width: 400, height: 400), CGSize(width: 300, height: 500), CGSize(width: 500, height: 300)])
    func alwaysFillsItsCircle(size: CGSize) throws {
        let portrait = try #require(Portrait(picture(size)))
        for zoom in [0.1, 0.6, 0.86, 1, 3, 9] {
            for move in [-5.0, 0, 5] {
                let rect = portrait.rect(PortraitFraming(zoom: zoom, x: move, y: -move).kept(for: portrait.shape), side: 100)
                #expect(rect.insetBy(dx: -0.01, dy: -0.01).contains(CGRect(x: 0, y: 0, width: 100, height: 100)), "zoom \(zoom), moved \(move): \(rect)")
            }
        }
    }

    @Test func photoAndItsPlaceAreKept() throws {
        let store = try #require(UserDefaults(suiteName: "portrait-test")), folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        store.removePersistentDomain(forName: "portrait-test")
        let framing = PortraitFraming(zoom: 0.8, x: 0.05, y: 0.1)
        try Profile(store: store, folder: folder).setPhoto(picture(CGSize(width: 300, height: 500)), framing: framing)
        let reopened = Profile(store: store, folder: folder)
        #expect(reopened.framing == framing)
        #expect(reopened.photo != nil)
        #expect(reopened.original?.size == CGSize(width: 300, height: 500))
        reopened.removePhoto()
        #expect(Profile(store: store, folder: folder).photo == nil)
    }
}

@MainActor
struct ReaderNoteTests {
    private func setUp(_ name: String) throws -> (Profile, Library) {
        let store = try #require(UserDefaults(suiteName: name))
        store.removePersistentDomain(forName: name)
        return (Profile(store: store, folder: .temporaryDirectory.appending(path: UUID().uuidString)), try Library.inMemory())
    }

    private let cover = UIGraphicsImageRenderer(size: CGSize(width: 30, height: 45)).image { UIColor.red.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 30, height: 45)) }

    @Test func writesOnceForEachShelfAndClearsWithIt() async throws {
        let (profile, library) = try setUp("note-once")
        try library.add(SampleService.book, cover: cover)
        await ReaderNote(profile: profile, library: library, service: SampleService(pace: .zero)).refresh()
        #expect(profile.note == SampleService.reader)

        // Same shelf: a service that only fails is never asked.
        let again = ReaderNote(profile: profile, library: library, service: SampleService(pace: .zero, failure: .offline))
        await again.refresh()
        #expect(again.text == SampleService.reader && again.progress == .still)

        // Changed shelf, but offline: the old note stays rather than an error.
        try library.add(BookFacts(title: "Dune", author: "Frank Herbert"), cover: cover)
        await again.refresh()
        #expect(again.text == SampleService.reader && again.progress == .still)

        try library.removeAll()
        await again.refresh()
        #expect(again.text.isEmpty && profile.note.isEmpty)
    }

    @Test func saysWhenItCannotBeWritten() async throws {
        let (profile, library) = try setUp("note-fails")
        try library.add(SampleService.book, cover: cover)
        let note = ReaderNote(profile: profile, library: library, service: SampleService(pace: .zero, failure: .offline))
        await note.refresh()
        #expect(note.progress == .failed(.offline) && note.text.isEmpty && profile.note.isEmpty)
    }
}

@MainActor
struct ArtworkTests {
    private func cover(_ title: [String], paper: CGFloat, ink: CGFloat) -> CGImage {
        ScannerScene.drawnCover(title: title, author: "Ada Marsh", paper: CGColor(gray: paper, alpha: 1), ink: CGColor(gray: ink, alpha: 1))
    }

    @Test func picksTheSameCoverInADifferentLightAndNothingElse() {
        let real = cover(["Quiet", "Rivers"], paper: 0.95, ink: 0.1), scan = cover(["Quiet", "Rivers"], paper: 0.6, ink: 0.25)
        let other = cover(["A", "Far Longer", "Title"], paper: 0.1, ink: 0.9)
        #expect(Artwork.best(for: scan, among: [UIImage(cgImage: other), UIImage(cgImage: real)])?.cgImage === real)
        #expect(Artwork.best(for: scan, among: [UIImage(cgImage: other)]) == nil)
        #expect(Artwork.best(for: scan, among: []) == nil)
    }

    @Test func onlyFetchesFromApplesPictureServers() async {
        let scan = cover(["Quiet"], paper: 0.9, ink: 0.1)
        #expect(await Artwork.find(for: scan, among: ["http://is1-ssl.mzstatic.com/a.jpg", "https://mzstatic.com.evil.example/a.jpg", "file:///etc/hosts", ""]) == nil)
    }

    @Test func theShelfKeepsTheArtworkInsteadOfTheScan() throws {
        let library = try Library.inMemory()
        let scan = UIImage(cgImage: cover(["Quiet"], paper: 0.6, ink: 0.2)), art = UIImage(cgImage: cover(["Quiet"], paper: 0.95, ink: 0.1))
        let book = try library.add(SampleService.book, cover: scan)
        let old = book.coverFile
        try library.setCover(art, light: CoverLight(cover: art), of: book)
        #expect(book.coverFile != old && library.covers.exists(book.coverFile) && !library.covers.exists(old))
    }

    @Test func aScanGetsItsDateAndPagesAfterwards() async throws {
        let library = try Library.inMemory()
        var facts = SampleService.book
        facts.releaseDate = nil; facts.pages = nil
        let page = BookPageModel(facts: facts, cover: UIImage(cgImage: cover(["Quiet"], paper: 0.9, ink: 0.1)), library: library, service: SampleService(pace: .zero))
        page.start()
        #expect(page.isFindingDetails)
        page.add()
        for _ in 0..<200 where page.isFindingDetails { try await Task.sleep(for: .milliseconds(10)) }
        #expect(page.facts.pages == 320 && page.book?.pages == 320 && page.book?.releaseDate == "2018-10-18")
    }

    @Test func theNameGoesInOnThePhone() {
        #expect(ReaderNote.words("{name} likes {name}\u{2019}s books", name: "Sam Reader") == "Sam likes Sam\u{2019}s books")
        #expect(ReaderNote.words("Sam and {na", name: "Sam") == "Sam and ")
        #expect(ReaderNote.words("{name} reads", name: " ") == "This reader reads")
    }
}
