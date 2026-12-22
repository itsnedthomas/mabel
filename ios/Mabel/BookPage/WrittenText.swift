import SwiftUI

/// A summary or an answer: paragraphs and bullets, growing as they're written.
struct WrittenText: View {
    let text: String
    let bullet: Color
    /// Between a paragraph and its bullets.
    var spacing: CGFloat = Theme.Gap.l

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(Array(TextBlock.parse(text).enumerated()), id: \.offset) { _, block in
                switch block {
                case .paragraph(let words): Text(verbatim: words).fixedSize(horizontal: false, vertical: true)
                case .bullets(let points): bullets(points)
                }
            }
        }
        .font(Theme.Text.body)
        .lineHeight(.multiple(factor: 1.5))
        .foregroundStyle(Theme.Colour.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bullets(_ points: [String]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Gap.s) {
            ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                HStack(alignment: .firstTextBaseline, spacing: Theme.Gap.m) {
                    Circle().fill(bullet).frame(width: 6, height: 6)
                        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5.5 }
                        .accessibilityHidden(true)
                    Text(verbatim: point).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Lines standing in for text that's on its way, with a slow sheen passing over them.
struct WaitingLines: View {
    let widths: [CGFloat]
    var centred = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let summary = WaitingLines(widths: [1, 0.96, 0.98, 0.62])
    static let centred = WaitingLines(widths: [0.96, 1, 0.94, 0.56], centred: true)
    static let answer = WaitingLines(widths: [0.94, 0.58])

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { time in
            let turn = time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2) / 2
            lines.foregroundStyle(sheen(at: reduceMotion ? -1 : turn * 2.4 - 0.7))
        }
        .accessibilityElement()
        .accessibilityLabel("Writing")
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: 13) {
            ForEach(Array(widths.enumerated()), id: \.offset) { _, width in
                ShortLine(width: width, centred: centred).frame(height: 11)
            }
        }
        .padding(.vertical, 6.5)
    }

    private func sheen(at place: Double) -> LinearGradient {
        LinearGradient(colors: [Theme.Colour.ink.opacity(0.07), Theme.Colour.ink.opacity(0.03), Theme.Colour.ink.opacity(0.07)],
                       startPoint: UnitPoint(x: place - 0.35, y: 0.4), endPoint: UnitPoint(x: place + 0.35, y: 0.6))
    }
}

private struct ShortLine: Shape {
    let width: CGFloat
    let centred: Bool
    func path(in rect: CGRect) -> Path {
        Path(roundedRect: CGRect(x: centred ? rect.width * (1 - width) / 2 : 0, y: 0, width: rect.width * width, height: rect.height), cornerRadius: rect.height / 2)
    }
}

/// Something didn't arrive.
struct TryAgain: View {
    let message: String
    var alignment = HorizontalAlignment.leading
    let action: () -> Void

    var body: some View {
        VStack(alignment: alignment, spacing: 0) {
            Text(message).font(Theme.Text.body).foregroundStyle(Theme.Colour.muted)
            Button(action: action) {
                Text("Try Again").font(Theme.Text.button).foregroundStyle(Theme.Colour.link)
                    .frame(minWidth: Theme.Size.tap, minHeight: Theme.Size.tap, alignment: Alignment(horizontal: alignment, vertical: .center))
                    .contentShape(.rect)
            }
            .buttonStyle(.pressed)
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
    }
}
