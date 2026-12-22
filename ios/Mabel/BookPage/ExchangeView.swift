import SwiftUI

/// One question and its answer.
struct ExchangeView: View {
    let exchange: BookPageModel.Exchange
    let light: CoverLight
    let isLast: Bool
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Gap.l) {
            Text(verbatim: exchange.question)
                .font(Theme.Text.body)
                .lineHeight(.multiple(factor: 1.5))
                .foregroundStyle(Theme.Colour.ink)
                .padding(.horizontal, Theme.Gap.l)
                .padding(.vertical, 10)
                .background(light.colour(.tint), in: .rect(topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 6, topTrailingRadius: 20, style: .continuous))
                .containerRelativeFrame(.horizontal, alignment: .trailing) { width, _ in width - Theme.Gap.edge * 2 - 72 }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityLabel("You asked: \(exchange.question)")
            answer
        }
    }

    @ViewBuilder private var answer: some View {
        switch exchange.progress {
        case .waiting:
            WaitingLines.answer
        case .writing, .done:
            VStack(alignment: .leading, spacing: Theme.Gap.m) {
                WrittenText(text: exchange.answer, bullet: light.colour(.bullet), spacing: Theme.Gap.m)
                    .textSelection(.enabled)
                SourceLinks(sources: exchange.sources)
            }
        case .failed(let error):
            if isLast {
                TryAgain(message: error.message("answer that"), action: onRetry)
            } else {
                Text(error.message("answer that")).font(Theme.Text.body).foregroundStyle(Theme.Colour.muted)
            }
        }
    }
}

private struct SourceLinks: View {
    let sources: [Source]

    private var links: [(url: URL, name: String)] {
        var seen: Set<String> = []
        return sources.compactMap { source in
            guard let url = URL(string: source.url), let scheme = url.scheme, ["https", "http"].contains(scheme), let host = url.host() else { return nil }
            let site = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
            // Two pages from one site need telling apart.
            return (url, seen.insert(site).inserted || source.title.isEmpty ? site : source.title)
        }
    }

    var body: some View {
        if !links.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(links.enumerated()), id: \.offset) { _, link in
                    Link(destination: link.url) {
                        HStack(spacing: Theme.Gap.s) {
                            Image(systemName: "globe").font(.system(size: 16))
                            Text(verbatim: link.name).font(Theme.Text.small).underline().lineLimit(2).multilineTextAlignment(.leading)
                        }
                        .foregroundStyle(Theme.Colour.muted)
                        .frame(minHeight: Theme.Size.tap)
                        .contentShape(.rect)
                    }
                    .accessibilityLabel("Source: \(link.name)")
                }
            }
            // The touch area is taller than the line it shows, so the gap above stays as drawn.
            .padding(.vertical, -12)
        }
    }
}
