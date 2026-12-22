import SwiftUI
import UIKit

/// Every colour, size and gap in Mabel, copied from the approved mockups. Views use these, never raw numbers for colour or type.
enum Theme {
    /// Radix Colors, light: a published system where each step of a scale has one job.
    /// 1-2 page, 3-5 controls, 6-8 borders, 9 solid marks, 11-12 text. https://www.radix-ui.com/colors
    private enum Sand {
        static let s2 = Color(hex: 0xF9F9F8), s3 = Color(hex: 0xF1F0EF), s4 = Color(hex: 0xE9E8E6), s6 = Color(hex: 0xDAD9D6)
        static let s9 = Color(hex: 0x8D8D86), s11 = Color(hex: 0x63635E), s12 = Color(hex: 0x21201C)
    }

    private enum Gold {
        static let g3 = Color(hex: 0xF2F0E7), g4 = Color(hex: 0xEAE6DB), g5 = Color(hex: 0xE1DCCF), g6 = Color(hex: 0xD8D0BF)
        static let g7 = Color(hex: 0xCBC0AA), g8 = Color(hex: 0xB9A88D), g11 = Color(hex: 0x71624B), g12 = Color(hex: 0x3B352B)
    }

    enum Colour {
        static let ink = Sand.s12
        static let muted = Sand.s11
        static let faint = Sand.s9
        static let hairline = Sand.s12.opacity(0.08)
        static let ground = Sand.s2

        /// Every main button: the plus, Add to Library, Scan Again, Send.
        static let button = Gold.g5
        static let buttonTop = Gold.g4
        static let buttonPressed = Gold.g6
        static let buttonEdge = Gold.g7
        static let buttonText = Gold.g12
        /// Words you can tap, and ticks.
        static let link = Gold.g11
        /// Filled marks, such as the zoom slider.
        static let mark = Gold.g8
        static let tint = Gold.g3
        static let tintIcon = Gold.g11
        static let red = Color(hex: 0xD9342B)

        static let sendGround = Sand.s3
        static let sendIcon = Sand.s9
        static let tick = Sand.s6
        static let ledgeFoot = Sand.s4
        static let dark = Sand.s12.opacity(0.78)
        static let dim = Color(hex: 0x111110)
        /// The drifting light behind the profile photo.
        static let drift = Gold.g7
        static let driftWarm = Color(hex: 0xFFDCAE)
        static let driftPale = Gold.g5
        static let profileTop = Gold.g3

        /// The pale warmth at the top of the shelf and settings pages.
        static let sky = LinearGradient(stops: [
            .init(color: Gold.g4, location: 0),
            .init(color: Gold.g3, location: 0.17),
            .init(color: ground, location: 0.38)
        ], startPoint: .top, endPoint: .bottom)
    }

    /// The mockups' sizes, as the text styles that match them, so they grow with the reader's own text size.
    enum Text {
        /// The brand's own letters: the word Mabel, your name, book titles and headings. Everything else stays in the system font.
        static var wordmark: Font { exposure(27, .title2) }
        static var title: Font { exposure(31, .title1) }
        static var section: Font { exposure(22, .title3) }
        /// The lines about what you like to read: the same letters, lighter, for more than a few words.
        static var note: Font { exposure(21, .title3, weight: 10) }

        private static func exposure(_ size: CGFloat, _ style: UIFont.TextStyle, weight: Int = -20) -> Font {
            // Anything Exposure can't draw, such as some accents, falls to the system serif.
            let serif = UIFontDescriptor.preferredFontDescriptor(withTextStyle: style).withDesign(.serif) ?? .preferredFontDescriptor(withTextStyle: style)
            guard UIFont(name: "ExposureTrialVAR-Exposure", size: size) != nil else {
                return Font(UIFontMetrics(forTextStyle: style).scaledFont(for: UIFont(descriptor: serif, size: size)))
            }
            let letters = UIFontDescriptor(fontAttributes: [
                .name: "ExposureTrialVAR-Exposure",
                .cascadeList: [serif],
                // The font's one dial, "EXPO": below 0 is bolder, above is finer.
                UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [0x4558_504F: weight]
            ])
            return Font(UIFontMetrics(forTextStyle: style).scaledFont(for: UIFont(descriptor: letters, size: size)))
        }

        static let heading = Font.system(.title3, weight: .semibold)          // 20
        static let button = Font.system(.body, weight: .semibold)             // 17
        static let row = Font.system(.body, weight: .medium)                  // 17
        static let large = Font.system(.body)                                 // 17
        static let body = Font.system(.callout)                               // 16
        static let small = Font.system(.subheadline)                          // 15
        static let smallStrong = Font.system(.subheadline, weight: .semibold) // 15
        static let label = Font.system(.footnote)                             // 13
        static let figure = Font.system(size: 40, weight: .semibold)
    }

    enum Gap {
        static let xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16, edge: CGFloat = 20, xl: CGFloat = 24
    }

    enum Size {
        static let tap: CGFloat = 44
        static let button: CGFloat = 48
        static let bar: CGFloat = 52
        static let tile: CGFloat = 104
        static let card: CGFloat = 20
        static let icon: CGFloat = 10
        /// The profile photo.
        static let photo: CGFloat = 112
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: 1)
    }
}

extension View {
    /// Draws a still shadow once and keeps the picture, instead of blurring it again on every frame.
    func drawnOnce(reach: CGFloat) -> some View { padding(reach).drawingGroup().padding(-reach) }

    /// The raised beige of the main buttons: a white rim and soft shadow, like the profile photo beside the plus.
    func raised<S: InsettableShape>(in shape: S, isPressed: Bool = false) -> some View {
        background {
            shape.fill(LinearGradient(colors: isPressed ? [Theme.Colour.button, Theme.Colour.buttonEdge] : [Theme.Colour.buttonTop, Theme.Colour.buttonPressed],
                                      startPoint: .top, endPoint: .bottom))
                .overlay { shape.inset(by: 2).stroke(.white.opacity(0.55), lineWidth: 1).mask(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .center)) }
                .overlay { shape.stroke(.white, lineWidth: 2) }
                .shadow(color: Theme.Colour.ink.opacity(0.16), radius: 6, y: 4)
        }
    }

    /// The white card used for tiles and settings groups.
    func card(radius: CGFloat = Theme.Size.card) -> some View {
        background(.white, in: .rect(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.Colour.ink.opacity(0.05)))
            .shadow(color: Theme.Colour.ink.opacity(0.04), radius: 1, y: 1)
            .shadow(color: Theme.Colour.ink.opacity(0.07), radius: 9, y: 7)
    }
}
