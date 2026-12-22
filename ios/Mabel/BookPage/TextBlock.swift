import Foundation

/// Plain text from the server, split into paragraphs and bullets. A line starting "- " is a bullet.
enum TextBlock: Equatable, Sendable {
    case paragraph(String)
    case bullets([String])

    static func parse(_ text: String) -> [TextBlock] {
        var blocks: [TextBlock] = []
        var joins = false
        for line in text.components(separatedBy: .newlines) {
            let line = line.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { joins = false; continue }
            // A bullet's dash can arrive before its words, so a lone one waits rather than showing as text.
            if line == "-" { continue }
            if line.hasPrefix("- ") {
                let point = line.dropFirst(2).trimmingCharacters(in: .whitespaces)
                if case .bullets(let points)? = blocks.last {
                    blocks[blocks.count - 1] = .bullets(points + [point])
                } else {
                    blocks.append(.bullets([point]))
                }
                joins = false
            } else if joins, case .paragraph(let start)? = blocks.last {
                blocks[blocks.count - 1] = .paragraph(start + " " + line)
            } else {
                blocks.append(.paragraph(line))
                joins = true
            }
        }
        return blocks
    }
}
