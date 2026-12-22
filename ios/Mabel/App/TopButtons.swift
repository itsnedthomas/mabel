import SwiftUI

/// The two round buttons over the shelf and the camera. They never leave the screen between the two:
/// the plus turns into a cross and the profile photo into the photo library.
struct TopButtons: View {
    let isScanning: Bool
    let photo: UIImage?
    /// Rings round the plus while the shelf is empty.
    let invites: Bool
    let onLeft: () -> Void
    let onRight: () -> Void

    var body: some View {
        HStack {
            Button(action: onLeft) { left }
                .accessibilityLabel(isScanning ? "Choose a Photo" : "Profile")
            Spacer()
            Button(action: onRight) { right }
                .accessibilityLabel(isScanning ? "Close Camera" : "Scan a Book")
        }
        .buttonStyle(.pressed)
        .padding(.horizontal, Theme.Gap.edge)
    }

    private var left: some View {
        ZStack {
            DarkCircle().opacity(isScanning ? 1 : 0)
            Group {
                if let photo {
                    Image(uiImage: photo).resizable().scaledToFill()
                } else {
                    ZStack {
                        Theme.Colour.tint
                        Image(systemName: "person.fill").font(.system(size: 19)).foregroundStyle(Theme.Colour.tintIcon)
                    }
                }
            }
            .frame(width: Theme.Size.tap, height: Theme.Size.tap)
            .clipShape(.circle)
            .overlay { Circle().stroke(.white, lineWidth: 2) }
            .shadow(color: Theme.Colour.ink.opacity(0.14), radius: 6, y: 4)
            .modifier(Morph(isShown: !isScanning))
            Image(systemName: "photo").font(.system(size: 18, weight: .medium)).foregroundStyle(.white).modifier(Morph(isShown: isScanning))
        }
        .frame(width: Theme.Size.tap, height: Theme.Size.tap)
        .contentShape(.circle)
    }

    private var right: some View {
        ZStack {
            Color.clear.raised(in: Circle())
                .opacity(isScanning ? 0 : 1)
            DarkCircle().opacity(isScanning ? 1 : 0)
            Image(systemName: "plus")
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(isScanning ? .white : Theme.Colour.buttonText)
                .rotationEffect(.degrees(isScanning ? 45 : 0))
        }
        .frame(width: Theme.Size.tap, height: Theme.Size.tap)
        .background { if invites { Rings().opacity(isScanning ? 0 : 1) } }
        .contentShape(.circle)
    }
}

private struct DarkCircle: View {
    var body: some View {
        Circle().fill(Theme.Colour.dark).overlay { Circle().strokeBorder(.white.opacity(0.14)) }
    }
}

/// One shape melting into another in the same place.
private struct Morph: ViewModifier {
    let isShown: Bool

    func body(content: Content) -> some View {
        content.scaleEffect(isShown ? 1 : 0.55).blur(radius: isShown ? 0 : 5).opacity(isShown ? 1 : 0)
    }
}

private struct Rings: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PhaseAnimator(reduceMotion ? [1] : [0, 1]) { phase in
            ZStack {
                Circle().fill(Theme.Colour.mark.opacity(0.12)).frame(width: 60 + 12 * phase, height: 60 + 12 * phase)
                Circle().fill(Theme.Colour.mark.opacity(0.18)).frame(width: 52 + 6 * phase, height: 52 + 6 * phase)
            }
        } animation: { _ in .easeInOut(duration: 1.3) }
        .allowsHitTesting(false)
    }
}
