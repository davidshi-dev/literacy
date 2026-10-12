import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import LiteracyKit

/// 002-viewing-capture FR-005: photos are read upright however the phone was held; the share sheet's
/// memory ceiling: large images are reduced on load.
struct UprightImageTests {
    /// A JPEG `width`×`height` stored as given, tagged with an EXIF orientation. Left half white, right half black.
    func jpeg(width: Int, height: Int, orientation: Int = 1) throws -> Data {
        let ctx = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: width / 2, y: 0, width: width - width / 2, height: height))
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(ctx.makeImage()),
                                   [kCGImagePropertyOrientation: orientation] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    @Test func aSmallImageKeepsItsSize() throws {
        let image = try #require(UprightImage.make(from: jpeg(width: 400, height: 300)))
        #expect(image.width == 400 && image.height == 300)
    }

    @Test func aPhotoTakenSidewaysComesOutUpright() throws {
        // Stored 400×300, tagged "rotate 90° clockwise to display": shown 300×400.
        let image = try #require(UprightImage.make(from: jpeg(width: 400, height: 300, orientation: 6)))
        #expect(image.width == 300 && image.height == 400)
    }

    @Test func anUpsideDownPhotoKeepsItsSizeAndIsTurnedOver() throws {
        let image = try #require(UprightImage.make(from: jpeg(width: 400, height: 300, orientation: 3)))
        #expect(image.width == 400 && image.height == 300)
        // The black half was on the right; turned 180° it is on the left.
        #expect(brightness(of: image, x: 50, y: 150) < 0.2)
        #expect(brightness(of: image, x: 350, y: 150) > 0.8)
    }

    @Test func aPhotoIsCroppedToTheShapeOfTheScreenItWasFramedOn() throws {
        // A 3:4 portrait photo framed on a taller 9:19.5 preview keeps the centre, full height.
        let data = try jpeg(width: 300, height: 400)
        let image = try #require(UprightImage.make(from: data, fillingAspect: 9.0 / 19.5))
        #expect(image.height == 400)
        #expect(abs(Double(image.width) / Double(image.height) - 9.0 / 19.5) < 0.01)
    }

    @Test func aWiderFrameCropsTheHeightInstead() throws {
        let image = try #require(UprightImage.make(from: jpeg(width: 300, height: 400), fillingAspect: 1))
        #expect(image.width == 300 && image.height == 300)
    }

    @Test func aLargeImageIsReducedToTheLongSideLimit() throws {
        let image = try #require(UprightImage.make(from: jpeg(width: 4000, height: 3000), maxLongSide: 1000))
        #expect(image.width == 1000 && image.height == 750)
    }

    @Test func unreadableDataGivesNothing() {
        #expect(UprightImage.make(from: Data("not an image".utf8)) == nil)
    }

    /// 0 (black) … 1 (white) at a pixel, counting from the top-left.
    func brightness(of image: CGImage, x: Int, y: Int) -> Double {
        var pixel = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        return Double(pixel[0]) / 255
    }
}
