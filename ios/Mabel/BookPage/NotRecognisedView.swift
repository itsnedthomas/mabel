import SwiftUI

/// Shown when the cover can't be matched to a real book.
struct NotRecognisedView: View {
    let cover: UIImage
    var coverHidden = false
    var textShown = true
    var onCoverFrame: (CGRect) -> Void = { _ in }
    let onScanAgain: () -> Void
    let onBack: () -> Void

    @State private var light = CoverLight.neutral
    @State private var top: CGFloat = 62

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                CoverView(image: cover, setting: .page(light))
                    .frame(width: coverSize.width, height: coverSize.height)
                    .reportingFrame(onCoverFrame)
                    .opacity(coverHidden ? 0 : 1)
                    .animation(nil, value: coverHidden)
                    .accessibilityElement()
                    .accessibilityAddTraits(.isImage)
                    .accessibilityLabel("The cover you scanned")
                    .padding(.top, 96)
                message.padding(.top, 44).rising(textShown, order: 1)
                Button("Scan Again", action: onScanAgain)
                    .buttonStyle(.action)
                    .padding(.top, 34)
                    .rising(textShown, order: 2)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Theme.Gap.edge)
            .padding(.bottom, Theme.Gap.xl)
            .background(alignment: .top) {
                PageLight(light: light, glow: 255).padding(.horizontal, -Theme.Gap.edge).offset(y: -top)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .background(.white)
        .overlay(alignment: .topLeading) { BackButton(action: onBack).padding(.horizontal, Theme.Gap.edge).rising(textShown, order: 0) }
        .onGeometryChange(for: CGFloat.self, of: \.safeAreaInsets.top) { top = $0 }
        .onAppear { light = CoverLight(cover: cover) }
    }

    private var message: some View {
        VStack(spacing: Theme.Gap.s) {
            Text("I Don\u{2019}t Recognise This Book")
                .font(Theme.Text.title)
                .foregroundStyle(Theme.Colour.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Try again with the whole front cover in view and no glare on it.")
                .font(Theme.Text.large)
                .lineHeight(.multiple(factor: 24 / 17))
                .foregroundStyle(Theme.Colour.muted)
                .padding(.horizontal, 38)
        }
        .multilineTextAlignment(.center)
    }

    private var coverSize: CGSize {
        let shape = cover.size.height > 0 && cover.size.width > 0 ? cover.size.width / cover.size.height : 0.7
        let width = min(190, 212 * shape)
        return CGSize(width: width, height: width / shape)
    }
}
