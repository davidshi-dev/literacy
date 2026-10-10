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

    /// 008-recognition-quality FR-030: the margin is 12 px, for the re-read crop and the stored crop.
    @Test func paddingIs12Pixels() {
        #expect(Crop.padding == 12)
    }

    @Test func cropsBoxWithPaddingAsJPEG() throws {
        // 200×50 px box at (100, 100) px.
        let box = CGRect(x: 0.1, y: 0.05, width: 0.2, height: 0.025)
        let crop = try decode(Crop.jpeg(from: image, box: box))
        #expect(crop.width == 200 + 2 * Crop.padding)
        #expect(crop.height == 50 + 2 * Crop.padding)
    }

    /// The re-read (008-recognition-quality FR-023) reads this: the padded box at full resolution, no encoding.
    @Test func paddedRegionIsTheBoxWithPaddingAtFullResolution() throws {
        let box = CGRect(x: 0.1, y: 0.05, width: 0.2, height: 0.025)
        let region = try Crop.padded(image, box: box)
        #expect(region.width == 200 + 2 * Crop.padding)
        #expect(region.height == 50 + 2 * Crop.padding)
        #expect(throws: Crop.Error.self) { try Crop.padded(image, box: CGRect(x: 2, y: 2, width: 0.1, height: 0.1)) }
    }

    @Test func clampsPaddingAtImageEdges() throws {
        let crop = try decode(Crop.jpeg(from: image, box: CGRect(x: 0, y: 0, width: 0.1, height: 0.01)))
        #expect(crop.width == 100 + Crop.padding)
        #expect(crop.height == 20 + Crop.padding)
    }

    @Test func scalesLargeCropsToMaxLongSide() throws {
        let crop = try decode(Crop.jpeg(from: image, box: CGRect(x: 0, y: 0, width: 1, height: 0.25)))
        #expect(max(crop.width, crop.height) == Crop.maxLongSide)
        #expect(crop.height == 307)   // 1000×(500 + 12 bottom padding) → 600×307
    }

    @Test func thumbnailShrinksACropAndKeepsItsShape() throws {
        let crop = try Crop.jpeg(from: image, box: CGRect(x: 0, y: 0, width: 1, height: 0.25))
        let thumbnail = try decode(try #require(Crop.thumbnail(crop, maxLongSide: 300)))
        #expect(thumbnail.width == 300)
        #expect(thumbnail.height == 154)
    }

    @Test func thumbnailLeavesSmallCropsAtTheirSize() throws {
        let crop = try Crop.jpeg(from: image, box: CGRect(x: 0.1, y: 0.05, width: 0.2, height: 0.025))
        let thumbnail = try decode(try #require(Crop.thumbnail(crop, maxLongSide: 600)))
        #expect(thumbnail.width == 200 + 2 * Crop.padding)
    }
}

struct CropPNGTests {
    /// 008-recognition-quality R6: report images are stored as PNG, whatever they came as.
    @Test func reencodesAJPEGCropAsPNG() throws {
        let image = TextImage.render([("好", CGPoint(x: 10, y: 10))], size: CGSize(width: 100, height: 100))
        let jpeg = try Crop.jpeg(from: image, box: CGRect(x: 0, y: 0, width: 1, height: 1))
        let png = try #require(Crop.png(jpeg))
        #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
    }
}
