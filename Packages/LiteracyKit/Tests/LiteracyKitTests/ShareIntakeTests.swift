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

    // MARK: Loading only what is shown

    /// Loads `items` the way the share sheet does: one at a time, told how many pictures are still wanted.
    func load(_ items: [SharedPayload]) async -> (payloads: [SharedPayload], loaded: Int) {
        var loaded = 0
        let payloads = await ShareIntake.load(count: items.count) { index, picturesLeft in
            if picturesLeft > 0 { loaded += 1 }
            return picturesLeft > 0 ? items[index] : .skipped(1)
        }
        return (payloads, loaded)
    }

    @Test func loadingStopsAfterTenPicturesAndCountsTheRest() async throws {
        let image = try png()
        let result = await load(Array(repeating: .image(image), count: 25))
        #expect(result.loaded == 10)
        let batch = ShareIntake.make(result.payloads)
        #expect(batch.count == 10 && batch.skipped == 15)
        #expect(batch.notice == "Read the first 10; skipped 15.")
    }

    @Test func aPdfUsesOnePictureSlotPerPage() async throws {
        let result = await load([.pdf(try pdf(pages: 8)), .image(try png()), .image(try png()), .image(try png())])
        #expect(result.loaded == 3)   // the PDF, then two images; the third image sees no free slot
        let batch = ShareIntake.make(result.payloads)
        #expect(batch.count == 10 && batch.skipped == 1)
    }

    @Test func textStillLoadsWhenThePicturesAreFull() async throws {
        let image = try png()
        var texts = 0
        let payloads = await ShareIntake.load(count: 12) { index, left in
            if index == 11 { texts += 1; return .text("好") }
            return left > 0 ? .image(image) : .skipped(1)
        }
        #expect(texts == 1)
        let batch = ShareIntake.make(payloads)
        #expect(batch.count == 11 && batch.skipped == 1)
    }

    @Test func aFiftyPageGetsOnlyTenPagesRenderedAndFortySkipped() throws {
        let batch = ShareIntake.make([.pdf(try pdf(pages: 50))])
        #expect(batch.count == 10 && batch.skipped == 40)
        var rendered = 0
        for index in 0..<batch.count where batch.source(at: index) != nil { rendered += 1 }
        #expect(rendered == 10)
    }

    @Test func aHugeImageDecodesAtTheBoundedSize() throws {
        let huge = try png(width: 6000, height: 4000)
        let batch = ShareIntake.make([.image(huge)])
        guard case .image(let image)? = batch.source(at: 0) else { Issue.record("decodes"); return }
        #expect(max(image.width, image.height) == UprightImage.defaultLongSide)
    }

    /// Pages are decoded one at a time, so the bytes decoded across a 20-photo share (each page shown in turn)
    /// are never held together: the largest single page is bounded, and what is kept is only the encoded files.
    @Test func aTwentyPhotoShareHoldsOnlyTenEncodedFilesAndOneDecodedPage() async throws {
        let image = try png(width: 4000, height: 3000)
        let result = await load(Array(repeating: .image(image), count: 20))
        #expect(result.loaded == 10)
        let batch = ShareIntake.make(result.payloads)
        var largest = 0
        for index in 0..<batch.count {
            guard case .image(let decoded)? = batch.source(at: index) else { Issue.record("decodes"); return }
            largest = max(largest, decoded.bytesPerRow * decoded.height)
        }
        let bound = UprightImage.defaultLongSide * UprightImage.defaultLongSide * 4   // 36 MB for one page
        #expect(largest <= bound)
        #expect(10 * image.count + bound < 60_000_000)   // well inside the extension's ~120 MB
    }
}
