import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import LiteracyKit

/// What a share becomes.
struct ShareIntakeTests {
    func png(width: Int = 40, height: Int = 30) throws -> Data {
        let ctx = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        let image = try #require(ctx.makeImage())
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    func pdf(pages: Int) throws -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 100, height: 100)
        let consumer = try #require(CGDataConsumer(data: data))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        for _ in 0..<pages {
            context.beginPage(mediaBox: &box)
            context.endPage()
        }
        context.closePDF()
        return data as Data
    }

    @Test func acceptsImagesPdfPagesTextAndALinkWithPageText() throws {
        let batch = ShareIntake.make([.image(try png()), .pdf(try pdf(pages: 2)), .text("天气很好"),
                                      .link(URL(string: "https://example.com")!, pageText: "好")])
        #expect(batch.count == 5)
        #expect(batch.skipped == 0 && batch.declined.isEmpty)
    }

    @Test func imagesAndPdfPagesDecodeToImages() throws {
        let batch = ShareIntake.make([.image(try png(width: 40, height: 30)), .pdf(try pdf(pages: 1))])
        for index in 0..<batch.count {
            guard case .image = batch.source(at: index) else { Issue.record("page \(index)"); return }
        }
    }

    @Test func textAndLinkTextDecodeToText() throws {
        let batch = ShareIntake.make([.text("天气很好"), .link(URL(string: "https://example.com")!, pageText: "好")])
        guard case .text("天气很好") = batch.source(at: 0), case .text("好") = batch.source(at: 1) else {
            Issue.record("wrong sources"); return
        }
    }

    @Test func keepsTheFirstTenImagesAndCountsTheRest() throws {
        let image = try png()
        let batch = ShareIntake.make(Array(repeating: .image(image), count: 12))
        #expect(batch.count == 10 && batch.skipped == 2)
        #expect(batch.notice == "Read the first 10; skipped 2.")
    }

    @Test func theNoticeHoldsBothTheSkippedPicturesAndTheDeclinedItem() throws {
        let image = try png()
        let batch = ShareIntake.make(Array(repeating: .image(image), count: 12) + [.unsupported])
        #expect(batch.notice == "Read the first 10; skipped 2. \(ShareIntake.unsupported)")
    }

    @Test func theLimitCountsPdfPagesAcrossTheWholeShare() throws {
        let batch = ShareIntake.make([.pdf(try pdf(pages: 8)), .pdf(try pdf(pages: 8))])
        #expect(batch.count == 10 && batch.skipped == 6)
    }

    @Test func declinesUnsupportedItemsWithAMessageAndKeepsTheRest() throws {
        let batch = ShareIntake.make([.unsupported, .image(try png()), .unsupported])
        #expect(batch.count == 1)
        #expect(batch.declined.count == 1)   // the same message is said once
        #expect(batch.notice == ShareIntake.unsupported)
        guard case .image = batch.source(at: 0) else { Issue.record("the image is still read"); return }
    }

    @Test func aLinkWithNoPageTextIsDeclinedAndNeverLoaded() {
        let batch = ShareIntake.make([.link(URL(string: "https://example.com")!, pageText: nil),
                                      .link(URL(string: "https://example.com")!, pageText: "  \n")])
        #expect(batch.count == 0)
        #expect(batch.declined.count == 1)
        #expect(batch.declined[0].contains("link"))
        #expect(batch.notice == ShareIntake.cantReadLink)
    }

    @Test func aPageUrlsTextIsTranslatedAndABareLinkInTheSameShareIsDeclined() {
        let url = URL(string: "https://example.com")!
        let batch = ShareIntake.make([.link(url, pageText: "天气很好"), .link(url, pageText: nil)])
        #expect(batch.count == 1)
        guard case .text("天气很好") = batch.source(at: 0) else { Issue.record("page text"); return }
        #expect(batch.declined == [ShareIntake.cantReadLink])
    }

    @Test func aPdfThatCannotBeReadIsDeclined() {
        let batch = ShareIntake.make([.pdf(Data("not a pdf".utf8))])
        #expect(batch.count == 0 && batch.declined.count == 1)
    }

    @Test func emptyTextIsIgnored() {
        #expect(ShareIntake.make([.text("  \n ")]).count == 0)
    }
}
