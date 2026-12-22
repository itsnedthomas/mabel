import Foundation
import Testing
@testable import Mabel

struct ScreensStreamTests {
    private static let done = "data: {\"type\":\"done\",\"sources\":[{\"title\":\"Atomic Habits\",\"url\":\"https://jamesclear.com\"}]}\n\n"

    private func read(_ text: String) throws -> [StreamEvent] {
        var stream = EventStream(), events: [StreamEvent] = []
        for byte in text.utf8 { if let event = try stream.read(byte) { events.append(event) } }
        if let event = try stream.close() { events.append(event) }
        return events
    }

    private func words(_ events: [StreamEvent]) -> String {
        events.reduce(into: "") { if case .delta(let piece) = $1 { $0 += piece } }
    }

    @Test func readsPiecesThenSources() throws {
        let events = try read(": hello\nevent: x\ndata: {\"type\":\"delta\",\"text\":\"Tiny caf\u{E9} \"}\r\n\r\ndata:{\"type\":\"delta\",\"text\":\"habits\"}\n\n" + Self.done)
        #expect(events.count == 3)
        #expect(words(events) == "Tiny caf\u{E9} habits")
        guard case .done(let sources)? = events.last else { Issue.record("No end"); return }
        #expect(sources.first?.url == "https://jamesclear.com")
    }

    @Test func theLastLineNeedsNoLineBreak() throws {
        #expect(try read("data: {\"type\":\"done\"}").count == 1)
    }

    @Test func anErrorEventStopsIt() {
        #expect(throws: MabelError.rateLimited) { try read("data: {\"type\":\"error\",\"code\":\"rate_limited\"}\n") }
        #expect(throws: MabelError.unavailable) { try read("data: {\"type\":\"error\",\"code\":\"something_new\"}\n") }
    }

    @Test func aMissingEndIsAFailure() {
        #expect(throws: MabelError.unavailable) { try read("data: {\"type\":\"delta\",\"text\":\"Tiny\"}\n\n") }
        #expect(throws: MabelError.unavailable) { try read("") }
        #expect(throws: MabelError.unavailable) { try read("data: {\"type\":\"del") }
    }
}

/// The whole service against a stand-in server.
@Suite(.serialized)
struct ScreensServiceTests {
    private func service(_ status: Int, _ body: String, pieces: Int = 1, error: URLError.Code? = nil) -> MabelAPI {
        StandInServer.reply = .init(status: status, body: Data(body.utf8), pieces: pieces, error: error)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StandInServer.self]
        return MabelAPI(host: "mabel.test", token: "test", session: URLSession(configuration: configuration))
    }

    private func words(_ stream: AsyncThrowingStream<StreamEvent, Error>) async throws -> String {
        var text = ""
        for try await event in stream { if case .delta(let piece) = event { text += piece } }
        return text
    }

    @Test func streamsLinesSplitAcrossPackets() async throws {
        let body = "data: {\"type\":\"delta\",\"text\":\"5\u{BD} hours \"}\n\ndata: {\"type\":\"delta\",\"text\":\"of it\"}\n\ndata: {\"type\":\"done\",\"sources\":[]}\n\n"
        #expect(try await words(service(200, body, pieces: 17).summary(of: SampleService.book)) == "5\u{BD} hours of it")
        #expect(StandInServer.lastRequest?.url?.absoluteString == "https://mabel.test/api/summary")
        #expect(StandInServer.lastRequest?.value(forHTTPHeaderField: "x-mabel-token") == "test")
    }

    @Test func saysWhatWentWrong() async {
        await #expect(throws: MabelError.rateLimited) { try await words(service(429, "{\"error\":{\"code\":\"rate_limited\",\"message\":\"\"}}").summary(of: SampleService.book)) }
        await #expect(throws: MabelError.notSetUp) { try await words(service(401, "").ask("Why?", about: SampleService.book, history: [])) }
        await #expect(throws: MabelError.unavailable) { try await service(500, "<html>").identify(cover: Data([1])) }
        await #expect(throws: MabelError.offline) { try await service(0, "", error: .notConnectedToInternet).identify(cover: Data([1])) }
        await #expect(throws: MabelError.notSetUp) { try await MabelAPI(host: "", token: "").identify(cover: Data([1])) }
    }

    @Test func readsAnIdentification() async throws {
        let found = try await service(200, "{\"status\":\"recognised\",\"book\":{\"title\":\"Dune\",\"author\":\"Frank Herbert\",\"releaseDate\":null,\"pages\":412}}").identify(cover: Data([1]))
        guard case .recognised(let book) = found else { Issue.record("Not recognised"); return }
        #expect(book.title == "Dune" && book.pages == 412 && book.releaseDate == nil)
        let missed = try await service(200, "{\"status\":\"unrecognised\",\"reason\":\"not_a_book\"}").identify(cover: Data([1]))
        if case .recognised = missed { Issue.record("Recognised") }
    }
}

private final class StandInServer: URLProtocol {
    struct Reply { var status: Int, body: Data, pieces: Int, error: URLError.Code? }
    nonisolated(unsafe) static var reply = Reply(status: 200, body: Data(), pieces: 1, error: nil)
    nonisolated(unsafe) static var lastRequest: URLRequest?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        Self.lastRequest = request
        let reply = Self.reply
        if let error = reply.error { client?.urlProtocol(self, didFailWithError: URLError(error)); return }
        guard let url = request.url, let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        let size = max(1, reply.body.count / reply.pieces)
        for start in stride(from: 0, to: reply.body.count, by: size) {
            client?.urlProtocol(self, didLoad: reply.body.subdata(in: start..<min(start + size, reply.body.count)))
        }
        client?.urlProtocolDidFinishLoading(self)
    }
}
