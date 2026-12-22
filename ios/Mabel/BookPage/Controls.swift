import SwiftUI

/// The main button: Add to Library, Scan Again.
struct ActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PillLabel(configuration: configuration)
            .foregroundStyle(Theme.Colour.buttonText)
            .raised(in: Capsule(), isPressed: configuration.isPressed)
            .modifier(Pressed(isPressed: configuration.isPressed))
    }
}

struct PillLabel<Label: View>: View {
    let label: Label

    init(configuration: ButtonStyleConfiguration) where Label == ButtonStyleConfiguration.Label { label = configuration.label }
    init(@ViewBuilder label: () -> Label) { self.label = label() }

    var body: some View {
        label
            .font(Theme.Text.button)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Theme.Gap.xl)
            .padding(.vertical, Theme.Gap.s)
            .frame(minWidth: 200, minHeight: Theme.Size.button)
    }
}

/// Shrinks a touch under the finger.
struct PressedButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(Pressed(isPressed: configuration.isPressed))
    }
}

extension ButtonStyle where Self == PressedButtonStyle {
    static var pressed: PressedButtonStyle { PressedButtonStyle() }
}

extension ButtonStyle where Self == ActionButtonStyle {
    static var action: ActionButtonStyle { ActionButtonStyle() }
}

private struct Pressed: ViewModifier {
    let isPressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(isPressed && reduceMotion ? 0.8 : 1)
            .animation(.snappy(duration: 0.18), value: isPressed)
    }
}

/// The pale, see-through surface of the back button and In Library.
struct GlassSurface<S: InsettableShape>: View {
    let shape: S

    var body: some View {
        shape.fill(.white.opacity(0.72))
            .overlay { shape.strokeBorder(.white.opacity(0.9), lineWidth: 1) }
            .background {
                // Drawn outside the shape only, or the shadow would grey the glass.
                ZStack {
                    shape.fill(Theme.Colour.ink.opacity(0.1)).offset(y: 6).blur(radius: 8)
                    shape.fill(Theme.Colour.ink.opacity(0.08)).offset(y: 1).blur(radius: 1)
                    shape.fill(.black).blendMode(.destinationOut)
                }
                .compositingGroup()
                .drawnOnce(reach: 32)
            }
    }
}

struct BackButton: View {
    let action: () -> Void

    var body: some View { GlassButton(icon: "chevron.left", name: "Back", action: action) }
}

/// A round button at the top of a page.
struct GlassButton: View {
    let icon: String
    let name: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Theme.Colour.ink)
                .frame(width: Theme.Size.tap, height: Theme.Size.tap)
                .background { GlassSurface(shape: Circle()) }
                .contentShape(Circle())
        }
        .buttonStyle(.pressed)
        .accessibilityLabel(name)
    }
}
