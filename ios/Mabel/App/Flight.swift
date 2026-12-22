import SwiftUI

/// A cover on its way between two places: camera to page, or shelf to page and back.
struct Flight: Equatable {
    let image: UIImage
    let light: CoverLight
    var rect: CGRect
    /// 0 is the bare picture from the scan, 1 is the standing book with its spine and shadow.
    var standing: Double
}

struct FlyingCover: View {
    let flight: Flight

    var body: some View {
        ZStack {
            CoverView(image: flight.image, setting: .page(flight.light)).opacity(flight.standing)
            Image(uiImage: flight.image).resizable().interpolation(.high).opacity(1 - flight.standing)
        }
        .frame(width: flight.rect.width, height: flight.rect.height)
        .position(x: flight.rect.midX, y: flight.rect.midY)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
