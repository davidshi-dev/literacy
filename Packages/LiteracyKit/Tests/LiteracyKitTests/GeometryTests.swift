import CoreGraphics
import Testing
@testable import LiteracyKit

struct GeometryTests {
    @Test func flipsVisionBottomLeftBoxToTopLeft() {
        let vision = CGRect(x: 0.1, y: 0.7, width: 0.5, height: 0.2)   // near the top of the image
        let box = Geometry.topLeft(fromVision: vision)
        #expect(box.origin.x.isApprox(0.1))
        #expect(box.origin.y.isApprox(0.1))
        #expect(box.width.isApprox(0.5))
        #expect(box.height.isApprox(0.2))
    }

    @Test func scalesNormalizedBoxToSize() {
        let rect = Geometry.rect(CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.1),
                                 in: CGSize(width: 400, height: 800))
        #expect(rect == CGRect(x: 100, y: 400, width: 200, height: 80))
    }
}

extension CGFloat {
    func isApprox(_ other: CGFloat) -> Bool { abs(self - other) < 1e-9 }
}
