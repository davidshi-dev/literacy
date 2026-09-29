import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import LiteracyKit

struct CropTests {
    let image = TextImage.render([], size: CGSize(width: 1000, height: 2000))

    func decode(_ data: Data) throws -> CGImage {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    @Test func cropsBoxWithPaddingAsJPEG() throws {
        // 200×50 px box at (100, 100) px.
        let box = CGRect(x: 0.1, y: 0.05, width: 0.2, height: 0.025)
        let crop = try decode(Crop.jpeg(from: image, box: box))
        #expect(crop.width == 200 + 2 * Crop.padding)
        #expect(crop.height == 50 + 2 * Crop.padding)
    }

    @Test func clampsPaddingAtImageEdges() throws {
        let crop = try decode(Crop.jpeg(from: image, box: CGRect(x: 0, y: 0, width: 0.1, height: 0.01)))
        #expect(crop.width == 100 + Crop.padding)
        #expect(crop.height == 20 + Crop.padding)
    }

    @Test func scalesLargeCropsToMaxLongSide() throws {
        let crop = try decode(Crop.jpeg(from: image, box: CGRect(x: 0, y: 0, width: 1, height: 0.25)))
        #expect(max(crop.width, crop.height) == Crop.maxLongSide)
        #expect(crop.height == 314)   // 1000×(500 + 24 bottom padding) → 600×314
    }

    @Test func thumbnailShrinksACropAndKeepsItsShape() throws {
        let crop = try Crop.jpeg(from: image, box: CGRect(x: 0, y: 0, width: 1, height: 0.25))
        let thumbnail = try decode(try #require(Crop.thumbnail(crop, maxLongSide: 300)))
        #expect(thumbnail.width == 300)
        #expect(thumbnail.height == 157)
    }

    @Test func thumbnailLeavesSmallCropsAtTheirSize() throws {
        let crop = try Crop.jpeg(from: image, box: CGRect(x: 0.1, y: 0.05, width: 0.2, height: 0.025))
        let thumbnail = try decode(try #require(Crop.thumbnail(crop, maxLongSide: 600)))
        #expect(thumbnail.width == 200 + 2 * Crop.padding)
    }
}
