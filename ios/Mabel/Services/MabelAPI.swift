import Foundation

/// The live service: Mabel's own server, which talks to Claude.
struct MabelAPI: MabelService {
    private let host: String
    private let token: String
    private let session: URLSession

    init(host: String, token: String, session: URLSession = .shared) {
        self.host = host
        self.token = token
        self.session = session
    }

    /// Reads the server and token this build was made with.
    init(bundle: Bundle = .main) {
        func value(_ key: String) -> String { (bundle.object(forInfoDictionaryKey: key) as? String ?? "").trimmingCharacters(in: .whitespaces) }
        self.init(host: value("MabelServerHost"), token: value("MabelAppToken"))
    }

    // MARK: Requests

    func identify(cover: Data) async throws -> Identification {
        struct Body: Encodable { var image: String; var quick = true }
        struct Answer: Decodable { var status: String; var book: BookFacts?; var reason: Identification.Reason? }

        let request = try request("identify", Body(image: cover.base64EncodedString()))
        do {
            let (data, response) = try await session.data(for: request)
            try Self.check(response, body: data)
            let answer = try JSONDecoder().decode(Answer.self, from: data)
            if answer.status == "recognised", let book = answer.book { return .recognised(book) }
            return .unrecognised(answer.reason ?? .unsure)
        } catch {
            throw Self.plain(error)
        }
    }

    func details(of book: BookFacts) async throws -> BookDetails {
        struct Line: Encodable { var title: String; var author: String }
        struct Body: Encodable { var book: Line }
        let request = try request("details", Body(book: Line(title: book.title, author: book.author)))
        do {
            let (data, response) = try await session.data(for: request)
            try Self.check(response, body: data)
            return try JSONDecoder().decode(BookDetails.self, from: data)
        } catch {
            throw Self.plain(error)
        }
    }

    func warmUp() async {
        await withTaskGroup { group in
            for path in ["identify", "summary"] {
                guard !host.isEmpty, let url = URL(string: "https://\(host)/api/\(path)") else { continue }
                group.addTask { [session] in _ = try? await session.data(for: URLRequest(url: url, timeoutInterval: 10)) }
            }
        }
    }

    func summary(of book: BookFacts) -> AsyncThrowingStream<StreamEvent, Error> {
        struct Body: Encodable { var book: BookFacts }
        return stream("summary", Body(book: book))
    }

    func ask(_ question: String, about book: BookFacts, history: [Turn]) -> AsyncThrowingStream<StreamEvent, Error> {
        struct Body: Encodable { var book: BookFacts; var history: [Turn]; var question: String }
        return stream("ask", Body(book: book, history: history, question: question))
    }

    func reader(of books: [BookFacts], named: Bool) -> AsyncThrowingStream<StreamEvent, Error> {
        struct Line: Encodable { var title: String; var author: String }
        struct Body: Encodable { var books: [Line]; var named: Bool }
        return stream("reader", Body(books: books.map { Line(title: $0.title, author: $0.author) }, named: named))
    }

    // MARK: Plumbing

    private func request(_ path: String, _ body: some Encodable) throws -> URLRequest {
        guard !host.isEmpty, !token.isEmpty, let url = URL(string: "https://\(host)/api/\(path)") else { throw MabelError.notSetUp }
        var request = URLRequest(url: url, timeoutInterval: 60)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(token, forHTTPHeaderField: "x-mabel-token")
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    private func stream(_ path: String, _ body: some Encodable) -> AsyncThrowingStream<StreamEvent, Error> {
        let request = Result { try request(path, body) }
        let session = session
        return AsyncThrowingStream { continuation in
            let work = Task {
                do {
                    let (bytes, response) = try await session.bytes(for: request.get())
                    try await Self.check(response, reading: bytes)
                    var events = EventStream()
                    for try await byte in bytes {
                        if let event = try events.read(byte) { continuation.yield(event) }
                        if events.isFinished { break }
                    }
                    if let event = try events.close() { continuation.yield(event) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: Self.plain(error))
                }
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }

    private struct Failure: Decodable {
        struct Detail: Decodable { var code: String }
        var error: Detail
    }

    private static func check(_ response: URLResponse, body: Data) throws {
        guard let status = (response as? HTTPURLResponse)?.statusCode, status != 200 else { return }
        if let failure = try? JSONDecoder().decode(Failure.self, from: body) { throw MabelError(code: failure.error.code) }
        throw status == 429 ? MabelError.rateLimited : status == 401 ? .notSetUp : .unavailable
    }

    private static func check(_ response: URLResponse, reading bytes: URLSession.AsyncBytes) async throws {
        guard (response as? HTTPURLResponse)?.statusCode != 200 else { return }
        var body = Data()
        for try await byte in bytes {
            body.append(byte)
            if body.count > 4096 { break }
        }
        try check(response, body: body)
    }

    /// Everything that can go wrong, as the four things the screens can say. Being cancelled isn't a failure.
    private static func plain(_ error: Error) -> Error {
        if error is CancellationError || (error as? URLError)?.code == .cancelled { return CancellationError() }
        if let error = error as? MabelError { return error }
        switch (error as? URLError)?.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff: return MabelError.offline
        default: return MabelError.unavailable
        }
    }
}
