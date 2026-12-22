import SwiftUI

/// The light a cover throws down its own page.
struct PageLight: View {
    let light: CoverLight
    /// Middle of the glow behind the cover, from the top of the screen.
    var glow: CGFloat = 190

    var body: some View {
        LinearGradient(stops: [
            .init(color: light.colour(.top), location: 0),
            .init(color: light.colour(.upper), location: 170 / 600),
            .init(color: light.colour(.lower), location: 340 / 600),
            .init(color: .white, location: 560 / 600)
        ], startPoint: .top, endPoint: .bottom)
        .frame(height: 600)
        .overlay(alignment: .top) {
            Capsule().fill(light.colour(.glow))
                .frame(width: 260, height: 240)
                .blur(radius: 44)
                .drawnOnce(reach: 110)
                .padding(.top, glow - 120)
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// What's left of it behind the top bar once the page has scrolled.
struct BarLight: View {
    let light: CoverLight

    var body: some View {
        LinearGradient(stops: [
            .init(color: light.colour(.top), location: 0),
            .init(color: light.colour(.tint), location: 110 / 260),
            .init(color: .white, location: 250 / 260)
        ], startPoint: .top, endPoint: .bottom)
        .frame(height: 260)
        .accessibilityHidden(true)
    }
}
