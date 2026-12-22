import Testing
import CoreGraphics
@testable import Mabel

@Test func blendingReachesBothEnds() {
    let a = Quad(rect: CGRect(x: 0, y: 0, width: 10, height: 10)), b = Quad(rect: CGRect(x: 20, y: 20, width: 40, height: 60))
    #expect(a.blended(to: b, 0) == a)
    #expect(a.blended(to: b, 1) == b)
}
