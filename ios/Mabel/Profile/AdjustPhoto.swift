import SwiftUI

/// Move and zoom the profile photo inside its circle.
struct AdjustPhoto: View {
    let photo: UIImage
    @State var framing: PortraitFraming
    let onDone: (UIImage, PortraitFraming) -> Void

    @State private var portrait: Portrait?
    @State private var drag = CGSize.zero
    @State private var pinch = 1.0
    @Environment(\.dismiss) private var dismiss

    private let side: CGFloat = 280

    private var live: PortraitFraming {
        let moved = PortraitFraming(zoom: framing.zoom * pinch, x: framing.x + drag.width / side, y: framing.y + drag.height / side)
        return portrait.map { moved.kept(for: $0.shape) } ?? moved
    }

    var body: some View {
        VStack(spacing: Theme.Gap.xl) {
            Text("Adjust Photo").font(Theme.Text.title).foregroundStyle(Theme.Colour.ink)
            circle
            Slider(value: Binding { live.zoom } set: { framing.zoom = $0; settle() }, in: PortraitFraming.zooms) {
                Text("Zoom")
            } minimumValueLabel: {
                Image(systemName: "minus.magnifyingglass")
            } maximumValueLabel: {
                Image(systemName: "plus.magnifyingglass")
            }
            .tint(Theme.Colour.mark)
            .foregroundStyle(Theme.Colour.muted)
            .frame(width: side)
            Button("Done") {
                if let portrait { onDone(portrait.framed(live), live) }
                dismiss()
            }
            .buttonStyle(.action)
            .disabled(portrait == nil)
        }
        .padding(.top, Theme.Gap.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.Colour.ground)
        .presentationDetents([.height(540)])
        .presentationDragIndicator(.visible)
        .task { portrait = await Portrait.make(photo) }
    }

    private var circle: some View {
        let rect = portrait?.rect(live, side: side) ?? .zero
        return ZStack(alignment: .topLeading) {
            Theme.Colour.tint
            if let portrait {
                Image(uiImage: portrait.image).resizable()
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
            }
        }
        .frame(width: side, height: side, alignment: .topLeading)
        .clipShape(.circle)
        .overlay { Circle().stroke(.white, lineWidth: 5) }
        .shadow(color: Theme.Colour.ink.opacity(0.16), radius: 14, y: 8)
        .contentShape(.circle)
        .gesture(
            DragGesture(minimumDistance: 0).onChanged { drag = $0.translation }.onEnded { _ in settle() }
                .simultaneously(with: MagnifyGesture().onChanged { pinch = $0.magnification }.onEnded { _ in settle() })
        )
        .accessibilityLabel("Your photo")
        .accessibilityHint("Drag to move it")
    }

    private func settle() {
        framing = live
        drag = .zero
        pinch = 1
    }
}
