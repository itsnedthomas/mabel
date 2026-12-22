#if DEBUG
import SwiftUI

/// Any screen with sample data, for checking against the mockups:
/// `-screen shelf|empty|book|saved|answered|unrecognised|profile|settings`, and
/// `-samples <folder>` for real covers, `-problem offline|unavailable|stalled`, `-facts long|bare`, `-many`, `-blank`, `-fly`.
struct SampleScreen: View {
    private enum Name: String { case shelf, empty, book, saved, answered, unrecognised, profile, settings }

    @State private var name: Name
    @State private var library: Library
    @State private var profile: Profile
    @State private var page: BookPageModel?
    @State private var landed = true
    @State private var coverFrame = CGRect.zero
    private let samples: Samples
    private let service: SampleService
    private let flies: Bool

    init?(arguments: [String]) {
        func value(_ flag: String) -> String? {
            arguments.firstIndex(of: flag).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
        }
        guard let name = value("-screen").flatMap(Name.init), let library = try? Library.inMemory(),
              let store = UserDefaults(suiteName: "samples") else { return nil }
        store.removePersistentDomain(forName: "samples")
        samples = Samples(folder: value("-samples").map { URL(filePath: $0) })
        flies = arguments.contains("-fly")

        var service = SampleService()
        switch value("-problem") {
        case "offline": service.failure = .offline
        case "unavailable": service.failure = .unavailable
        case "stalled": service.stalls = true
        default: break
        }
        self.service = service

        let profile = Profile(store: store, folder: .temporaryDirectory.appending(path: UUID().uuidString))
        if !arguments.contains("-blank") {
            profile.name = "Sam Reader"
            if let photo = samples.image("portrait") { try? profile.setPhoto(photo, framing: PortraitFraming(zoom: 0.86, y: 0.07)) }
        }

        var facts = SampleService.book
        if value("-facts") == "long" {
            facts.title = "The Extraordinarily Long and Winding History of Practically Everything That Ever Happened, Volume Two"
            facts.author = "Bartholomew Featherstonehaugh-Cholmondeley and Persephone Okonkwo-Villanueva"
        } else if value("-facts") == "bare" {
            facts = BookFacts(title: "Dune", author: "", releaseDate: "1965", pages: nil, description: nil)
        }

        if name != .empty { samples.fill(library, times: arguments.contains("-many") ? 4 : 1) }
        switch name {
        case .book:
            if let book = library.book(matching: facts) { try? library.remove(book) }
            _page = State(initialValue: library.page(for: facts, cover: samples.cover("atomic", facts.title), service: service))
        case .saved, .answered:
            let book = try? library.add(facts, cover: samples.cover("atomic", facts.title))
            if let book {
                if service.failure == nil, !service.stalls { try? library.setSummary(SampleService.summary, of: book) }
                if name == .answered { samples.converse(about: book, in: library) }
                _page = State(initialValue: library.page(for: book, service: service))
            }
        default: break
        }
        _name = State(initialValue: name)
        _library = State(initialValue: library)
        _profile = State(initialValue: profile)
        _landed = State(initialValue: !flies)
    }

    var body: some View {
        switch name {
        case .shelf, .empty:
            RootView(library: library, profile: profile, service: service)
        case .book, .saved, .answered:
            if let page {
                BookPageView(model: page, coverHidden: !landed, textShown: landed, holdsFirstQuestion: name == .answered) {
                    coverFrame = $0
                } onBack: { name = .shelf }
                .overlay { if !landed { flight } }
            }
        case .unrecognised:
            NotRecognisedView(cover: samples.notebook, onScanAgain: {}, onBack: { name = .shelf })
        case .profile:
            ProfileView(profile: profile, library: library, service: service, onSettings: { name = .settings }, onBack: { name = .shelf })
        case .settings:
            SettingsView(library: library) { name = .profile }
        }
    }

    /// Marks the frame the page reports, then lands, to show the two line up.
    private var flight: some View {
        Rectangle().stroke(.red, lineWidth: 1)
            .frame(width: coverFrame.width, height: coverFrame.height)
            .position(x: coverFrame.midX, y: coverFrame.midY)
            .ignoresSafeArea()
            .task {
                try? await Task.sleep(for: .seconds(3))
                landed = true
            }
    }
}

@MainActor
private struct Samples {
    let folder: URL?

    private static let books: [(file: String, title: String, author: String, date: String, pages: Int)] = [
        ("atomic", "Atomic Habits", "James Clear", "2018-10-18", 320),
        ("shoe", "Shoe Dog", "Phil Knight", "2016-04-26", 400),
        ("zero", "Zero to One", "Peter Thiel", "2014-09-18", 224),
        ("lean", "The Lean Startup", "Eric Ries", "2011-10-06", 336),
        ("money", "The Psychology of Money", "Morgan Housel", "2020-09-08", 256),
        ("rich", "Rich Dad Poor Dad", "Robert T. Kiyosaki", "2017-04-11", 336),
        ("sapiens", "Sapiens", "Yuval Noah Harari", "2014-09-04", 528),
        ("deep", "Deep Work", "Cal Newport", "2016-01-05", 304),
        ("never", "Never Split the Difference", "Chris Voss", "2016-05-19", 288)
    ]

    func image(_ name: String) -> UIImage? {
        folder.flatMap { UIImage(contentsOfFile: $0.appending(path: "\(name).jpg").path) }
    }

    func cover(_ name: String, _ title: String) -> UIImage { image(name) ?? drawn(title) }

    func fill(_ library: Library, times: Int) {
        for round in 0..<times {
            for (index, book) in Self.books.enumerated() {
                let facts = BookFacts(title: round == 0 ? book.title : "\(book.title) \(round + 1)", author: book.author, releaseDate: book.date, pages: book.pages)
                _ = try? library.add(facts, cover: cover(book.file, book.title), summary: SampleService.summary,
                                     addedAt: Date(timeIntervalSinceNow: -Double(round * 100 + index)))
            }
        }
    }

    func converse(about book: Book, in library: Library) {
        try? library.append(.user, SampleService.ruleQuestion, to: book)
        try? library.append(.assistant, SampleService.ruleAnswer, to: book)
        try? library.append(.user, SampleService.salesQuestion, to: book)
        try? library.append(.assistant, SampleService.salesAnswer, sources: SampleService.salesSources, to: book)
    }

    private func drawn(_ title: String) -> UIImage {
        let hue = CGFloat(title.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 100) / 100
        return UIGraphicsImageRenderer(size: CGSize(width: 300, height: 460)).image { context in
            UIColor(hue: hue, saturation: 0.5, brightness: 0.6, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 300, height: 460))
            (title as NSString).draw(in: CGRect(x: 30, y: 60, width: 240, height: 340),
                                     withAttributes: [.font: UIFont.boldSystemFont(ofSize: 40), .foregroundColor: UIColor.white])
        }
    }

    /// The mockup's green notebook.
    var notebook: UIImage {
        let size = CGSize(width: 150, height: 212)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 4
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            func gradient(_ colours: [UInt32], _ stops: [CGFloat], _ rect: CGRect, to end: CGPoint) {
                context.cgContext.saveGState()
                context.cgContext.clip(to: rect)
                let colours = colours.map { UIColor(Color(hex: $0)).cgColor } as CFArray
                if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colours, locations: stops) {
                    context.cgContext.drawLinearGradient(gradient, start: rect.origin, end: end, options: [.drawsAfterEndLocation])
                }
                context.cgContext.restoreGState()
            }
            gradient([0x46675F, 0x35544C, 0x2A463F], [0, 0.48, 1], CGRect(origin: .zero, size: size), to: CGPoint(x: 150, y: 150))
            gradient([0x1B302B, 0x25403A, 0x182B26], [0, 0.45, 1], CGRect(x: 124, y: 0, width: 7, height: 212), to: CGPoint(x: 131, y: 0))
        }
    }
}
#endif
