import SwiftUI

struct Fact: Identifiable {
    let icon: String
    let value: String
    let name: String
    var id: String { name }
}

/// White tiles in a row, sharing the width. At the largest text sizes they stack instead.
struct FactTiles: View {
    let facts: [Fact]
    let tint: Color
    let ink: Color
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Theme.Gap.s)) : AnyLayout(HStackLayout(spacing: Theme.Gap.s))
        layout {
            ForEach(facts) { fact in
                VStack(spacing: 0) {
                    Image(systemName: fact.icon)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(ink)
                        .frame(width: 32, height: 32)
                        .background(tint, in: .rect(cornerRadius: Theme.Size.icon, style: .continuous))
                        .padding(.bottom, Theme.Gap.s)
                    Text(fact.value.isEmpty ? "0000" : fact.value)
                        .font(Theme.Text.button)
                        .monospacedDigit()
                        .foregroundStyle(Theme.Colour.ink)
                        .opacity(fact.value.isEmpty ? 0 : 1)
                        .overlay { Capsule().fill(Theme.Colour.ink.opacity(0.07)).frame(height: 11).opacity(fact.value.isEmpty ? 1 : 0) }
                    Text(fact.name)
                        .font(Theme.Text.label)
                        .foregroundStyle(Theme.Colour.muted)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, Theme.Gap.s)
                .padding(.vertical, Theme.Gap.m)
                .frame(maxWidth: .infinity, minHeight: Theme.Size.tile)
                .card()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(fact.name)
                .accessibilityValue(fact.value.isEmpty ? "Finding out" : fact.value)
            }
        }
    }
}
