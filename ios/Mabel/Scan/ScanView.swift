import SwiftUI

/// The camera screen: the live view, then the frozen frame with its cover lifting off and flattening.
/// The two round buttons belong to RootView, which keeps them still while this grows underneath.
struct ScanView: View {
    let scan: ScanModel
    let camera: CameraSession
    /// Hidden once the cover has been handed to its page.
    var coverHidden = false

    var body: some View {
        GeometryReader { proxy in
            let screen = proxy.size
            ZStack(alignment: .topLeading) {
                Theme.Colour.dim
                if let found = scan.found {
                    FrozenCover(found: found, screen: screen, flatness: scan.flatness, dimmed: scan.dimmed, coverHidden: coverHidden,
                                shines: scan.trouble == nil)
                } else if let photo = scan.photo {
                    // Whole, as it will be laid once its cover is found, so nothing jumps.
                    Still(image: photo, soft: scan.soft, fit: .showing(Quad(rect: CGRect(origin: .zero, size: photo.size)), image: photo.size, screen: screen))
                    Theme.Colour.dim.opacity(scan.trouble == nil ? 0 : 0.6)
                } else if camera.permission == .allowed {
                    CameraPreview(session: camera)
                }
                foot.frame(width: screen.width, height: screen.height, alignment: .bottom)
            }
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder private var foot: some View {
        VStack(spacing: Theme.Gap.l) {
            if let trouble = scan.trouble {
                line(trouble.line)
                if trouble.canRetry { DarkButton(title: "Try Again") { scan.retry() } }
            } else if scan.found == nil, scan.photo == nil {
                if camera.permission == .refused {
                    line("Mabel needs the camera to see your book")
                    DarkButton(title: "Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                } else {
                    line("Point at a book cover")
                }
            }
        }
        .padding(.horizontal, Theme.Gap.edge)
        .padding(.bottom, 72)
        .animation(.easeOut(duration: 0.25), value: scan.trouble)
        .animation(.easeOut(duration: 0.25), value: scan.found == nil)
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .font(Theme.Text.row)
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .shadow(color: .black.opacity(0.5), radius: 8)
            .transition(.opacity)
    }
}

/// Where the flat cover waits while the book is being named.
enum FlatCover {
    static func rect(for cover: CGSize, in screen: CGSize) -> CGRect {
        let shape = cover.width / max(cover.height, 1)
        let height = min(screen.height * 0.46, (screen.width - 120) / shape)
        let size = CGSize(width: height * shape, height: height)
        return CGRect(x: (screen.width - size.width) / 2, y: screen.height * 0.45 - size.height / 2, width: size.width, height: size.height)
    }
}

private struct FrozenCover: View {
    let found: ScanModel.Found
    let screen: CGSize
    let flatness: CGFloat
    let dimmed: Bool
    let coverHidden: Bool
    let shines: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The live camera fills the screen, so a frozen frame must too or it would jump.
        let fit = FrameFit.showing(found.fromLibrary ? found.quad : nil, image: found.image.size, screen: screen)
        let lying = found.quad.map(fit.point)
        let flat = FlatCover.rect(for: found.flat.size, in: screen)
        let end = Quad(rect: flat)

        ZStack(alignment: .topLeading) {
            Still(image: found.image, soft: found.soft, fit: fit, softness: flatness)
            Theme.Colour.dim.opacity(dimmed ? 0.6 + 0.14 * flatness : 0)
            if !coverHidden {
                Image(uiImage: found.flat)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: flat.width, height: flat.height)
                    .modifier(CornerPin(from: lying, to: end, progress: flatness))
                    .accessibilityLabel("The cover you scanned")
                ShineBorder(from: lying, to: end, progress: flatness, moving: shines && !reduceMotion)
                    .opacity(dimmed ? 1 : 0)
            }
        }
        .frame(width: screen.width, height: screen.height, alignment: .topLeading)
        .clipped()
    }
}

/// A photo laid exactly where FrameFit says, over a soft copy of itself where it doesn't reach the edges.
private struct Still: View {
    let image: CGImage
    let soft: CGImage?
    let fit: FrameFit
    /// 1 shows only the soft copy.
    var softness: CGFloat = 0

    var body: some View {
        let rect = fit.rect(image.size)
        ZStack(alignment: .topLeading) {
            Color.clear.overlay { if let soft { Image(decorative: soft, scale: 1).resizable().scaledToFill() } }.clipped()
            Image(decorative: image, scale: 1)
                .resizable()
                .frame(width: rect.width, height: rect.height)
                .offset(x: rect.minX, y: rect.minY)
            if let soft {
                Image(decorative: soft, scale: 1)
                    .resizable()
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
                    .opacity(softness)
            }
        }
    }
}

private struct DarkButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PillLabel { Text(title).foregroundStyle(.white) }
                .background(Theme.Colour.dark, in: .capsule)
                .overlay { Capsule().strokeBorder(.white.opacity(0.14)) }
        }
        .buttonStyle(.pressed)
    }
}

extension CGImage {
    var size: CGSize { CGSize(width: width, height: height) }
}
