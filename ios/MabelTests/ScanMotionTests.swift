import Testing
import SwiftUI
@testable import Mabel

@Suite struct ScanMotionTests {
    let size = CGSize(width: 300, height: 460)
    let tilted = Quad(CGPoint(x: 95, y: 282), CGPoint(x: 337, y: 242), CGPoint(x: 343, y: 718), CGPoint(x: 32, y: 660))

    @Test func pinLandsOnEveryCorner() throws {
        let t = try #require(Homography.projection(size, to: tilted))
        let flat = Quad(rect: CGRect(origin: .zero, size: size))
        for (a, b) in zip(flat.corners, tilted.corners) {
            let p = Homography.apply(t, to: a)
            #expect(abs(p.x - b.x) < 0.001 && abs(p.y - b.y) < 0.001)
        }
    }

    @Test func pinEndsPerfectlyFlat() throws {
        let end = Quad(rect: CGRect(x: 131, y: 80, width: 140, height: 217))
        let t = CornerPin(from: tilted, to: end, progress: 1).effectValue(size: size)
        #expect(abs(t.m13) < 1e-9 && abs(t.m23) < 1e-9)
        #expect(Homography.apply(t, to: CGPoint(x: 300, y: 460)) == CGPoint(x: 271, y: 297))
    }

    @Test func collapsedCornersAreRefused() {
        let line = Quad(.zero, CGPoint(x: 1, y: 0), CGPoint(x: 2, y: 0), CGPoint(x: 3, y: 0))
        #expect(Homography.projection(size, to: line) == nil)
    }

    @Test func pickedPhotoShowsTheWholeCover() {
        let screen = CGSize(width: 402, height: 874)
        let quad = Quad(CGPoint(x: 297, y: 343), CGPoint(x: 990, y: 229), CGPoint(x: 1005, y: 1590), CGPoint(x: 118, y: 1422))
        let fit = FrameFit.showing(quad, image: CGSize(width: 1200, height: 1600), screen: screen)
        for p in quad.corners.map(fit.point) {
            #expect(CGRect(origin: .zero, size: screen).contains(p))
        }
    }

    @Test func revealCoversTheScreenAtTheEnd() {
        let screen = CGRect(x: 0, y: 0, width: 402, height: 874)
        let shape = CircleReveal(centre: CGPoint(x: 360, y: 84), progress: 1).path(in: screen)
        #expect(shape.boundingRect.contains(screen) && shape.contains(CGPoint(x: 1, y: 873)))
        #expect(CircleReveal(centre: .zero, progress: 0).path(in: screen).isEmpty)
    }
}
