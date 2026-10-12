import CoreGraphics
import Foundation
import Testing
@testable import LiteracyKit

/// 002-viewing-capture FR-016: each PDF page is read like a photo.
struct PDFPagesTests {
    /// A PDF with pages of the given sizes in points.
    func pdf(_ sizes: [CGSize]) throws -> Data {
        let data = NSMutableData()
        let consumer = try #require(CGDataConsumer(data: data))
        var first = CGRect(origin: .zero, size: sizes[0])
        let context = try #require(CGContext(consumer: consumer, mediaBox: &first, nil))
        for size in sizes {
            var box = CGRect(origin: .zero, size: size)
            context.beginPage(mediaBox: &box)
            context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: size.width / 2, height: size.height))
            context.endPage()
        }
        context.closePDF()
        return data as Data
    }

    @Test func countsPages() throws {
        let pages = try #require(PDFPages(data: pdf([CGSize(width: 200, height: 300), CGSize(width: 200, height: 300)])))
        #expect(pages.count == 2)
    }

    @Test func rendersAPageAtItsPointSizeWhenSmall() throws {
        let pages = try #require(PDFPages(data: pdf([CGSize(width: 200, height: 300)])))
        let image = try #require(pages.image(at: 0))
        #expect(image.width == 200 && image.height == 300)
    }

    @Test func aLargePageIsReducedToTheLongSideLimit() throws {
        let pages = try #require(PDFPages(data: pdf([CGSize(width: 2000, height: 1000)])))
        let image = try #require(pages.image(at: 0, maxLongSide: 500))
        #expect(image.width == 500 && image.height == 250)
    }

    @Test func aSmallPageIsNotEnlarged() throws {
        let pages = try #require(PDFPages(data: pdf([CGSize(width: 200, height: 300)])))
        let image = try #require(pages.image(at: 0, maxLongSide: 3000))
        #expect(image.width == 200)
    }

    @Test func aPageOutOfRangeGivesNothing() throws {
        let pages = try #require(PDFPages(data: pdf([CGSize(width: 200, height: 300)])))
        #expect(pages.image(at: 1) == nil)
    }

    @Test func dataThatIsNotAPDFGivesNothing() {
        #expect(PDFPages(data: Data("hello".utf8)) == nil)
    }
}
