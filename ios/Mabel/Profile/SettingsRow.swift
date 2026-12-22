import SwiftUI

/// One line of a white settings card.
struct SettingsRow: View {
    let icon: String
    let title: String
    var colour = Theme.Colour.ink
    var leads = false

    var body: some View {
        HStack(spacing: Theme.Gap.m) {
            Image(systemName: icon).symbolRenderingMode(.monochrome).font(.system(size: 18)).frame(width: 22).accessibilityHidden(true)
            Text(title).font(Theme.Text.row).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if leads {
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.Colour.faint).accessibilityHidden(true)
            }
        }
        .foregroundStyle(colour)
        .padding(.horizontal, Theme.Gap.l)
        .padding(.vertical, Theme.Gap.s)
        .frame(minHeight: 56)
        .contentShape(.rect)
    }
}

struct RowLine: View {
    var body: some View {
        Theme.Colour.hairline.frame(height: 1).padding(.leading, 50)
    }
}

/// Darkens the row a touch while it's pressed.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(Theme.Colour.ink.opacity(configuration.isPressed ? 0.05 : 0))
    }
}

extension ButtonStyle where Self == RowButtonStyle {
    static var row: RowButtonStyle { RowButtonStyle() }
}
