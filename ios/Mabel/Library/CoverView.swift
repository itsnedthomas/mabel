import SwiftUI

/// A book standing upright: the cover with its spine, edge and shadow. Size it with a frame.
struct CoverView: View {
    enum Setting: Equatable {
        case shelf, page(CoverLight), bar(CoverLight)
    }

    var image: UIImage?
    /// Fades in on top, so the cover never thins out halfway.
    var artwork: UIImage?
    var setting = Setting.shelf
    /// Shown while the picture is being read.
    var placeholder = Color.white

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 2, bottomLeadingRadius: 2, bottomTrailingRadius: 4, topTrailingRadius: 4, style: .continuous)
    }

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().interpolation(.high).scaledToFill()
                } else {
                    placeholder
                }
            }
            .overlay { if let artwork { Image(uiImage: artwork).resizable().interpolation(.high).scaledToFill().transition(.opacity) } }
            .overlay(alignment: .leading) { if setting.showsSpine { spine } }
            .clipShape(shape)
            .overlay { shape.strokeBorder(setting.shadow.opacity(0.18), lineWidth: 0.5) }
            .background { ZStack { shadows }.drawnOnce(reach: 64) }
            .contentShape(shape)
    }

    private var spine: some View {
        LinearGradient(stops: [
            .init(color: .white.opacity(0.28), location: 0),
            .init(color: .black.opacity(0.14), location: 0.45),
            .init(color: .white.opacity(0.16), location: 0.62),
            .init(color: .white.opacity(0), location: 1)
        ], startPoint: .leading, endPoint: .trailing)
        .frame(width: 9)
    }

    @ViewBuilder private var shadows: some View {
        let colour = setting.shadow
        switch setting {
        case .shelf:
            shape.inset(by: 4).fill(colour.opacity(0.26)).offset(y: 12).blur(radius: 8)
            shape.fill(colour.opacity(0.22)).offset(y: 1).blur(radius: 1)
        case .page:
            shape.inset(by: 8).fill(colour.opacity(0.36)).offset(y: 24).blur(radius: 17)
            shape.fill(colour.opacity(0.18)).offset(y: 2).blur(radius: 2)
        case .bar:
            shape.fill(colour.opacity(0.24)).offset(y: 3).blur(radius: 4)
        }
    }
}

private extension CoverView.Setting {
    var showsSpine: Bool { if case .bar = self { false } else { true } }

    var shadow: Color {
        switch self {
        case .shelf: Theme.Colour.ink
        case .page(let light), .bar(let light): light.colour(.shadow)
        }
    }
}

/// A cover from the library, read in the background the first time it's needed.
struct SavedCover: View {
    let book: Book
    let covers: CoverStore
    @State private var image: UIImage?

    var body: some View {
        CoverView(image: image ?? covers.ready(book.coverFile, side: CoverStore.shelfSide), placeholder: book.light.colour(.tint))
            .task(id: book.coverFile) { image = await covers.load(book.coverFile, side: CoverStore.shelfSide) }
    }
}
