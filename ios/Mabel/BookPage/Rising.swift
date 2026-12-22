import SwiftUI

extension View {
    /// Rises into place a moment after the one before it. With Reduce Motion it only fades.
    func rising(_ isShown: Bool, order: Int) -> some View {
        modifier(Rising(isShown: isShown, order: order))
    }

    /// Tells the scan animation exactly where the cover sits, in screen points.
    func reportingFrame(_ report: @escaping (CGRect) -> Void) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { report($0) }
    }
}

private struct Rising: ViewModifier {
    let isShown: Bool
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isShown ? 1 : 0)
            .offset(y: isShown || reduceMotion ? 0 : 22)
            .animation(isShown ? .smooth(duration: 0.5).delay(Double(order) * 0.06) : nil, value: isShown)
    }
}
