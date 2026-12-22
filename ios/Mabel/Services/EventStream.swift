import Foundation

/// Turns the server's event stream into events, however the bytes happen to be cut up on the way.
struct EventStream {
    private var line = Data()
    private(set) var isFinished = false

    private struct Message: Decodable {
        var type: String
        var text: String?
        var sources: [Source]?
        var code: String?
    }

    /// One byte in, and an event out when it completes one.
    mutating func read(_ byte: UInt8) throws -> StreamEvent? {
        guard byte == UInt8(ascii: "\n") else { line.append(byte); return nil }
        defer { line.removeAll(keepingCapacity: true) }
        return try event(from: line)
    }

    /// Call when the connection closes. A stream that stops without `done` was cut off.
    mutating func close() throws -> StreamEvent? {
        let last = line.isEmpty ? nil : try event(from: line)
        line.removeAll()
        guard isFinished else { throw MabelError.unavailable }
        return last
    }

    private mutating func event(from line: Data) throws -> StreamEvent? {
        guard !isFinished else { return nil }
        let text = String(decoding: line, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix("data:") else { return nil }
        guard let message = try? JSONDecoder().decode(Message.self, from: Data(text.dropFirst(5).utf8)) else { throw MabelError.unavailable }
        switch message.type {
        case "delta":
            return message.text.map(StreamEvent.delta)
        case "done":
            isFinished = true
            return .done(message.sources ?? [])
        case "error":
            isFinished = true
            throw MabelError(code: message.code)
        default:
            return nil
        }
    }
}

extension MabelError {
    init(code: String?) {
        switch code {
        case "rate_limited": self = .rateLimited
        case "unauthorized": self = .notSetUp
        default: self = .unavailable
        }
    }
}
