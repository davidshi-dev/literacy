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

    /// Counts what a share actually does: items read from the sharing app, and pages decoded.
    final class Counts: @unchecked Sendable {
        private let lock = NSLock()
        private var _loads = 0, _images: [Data] = [], _pdfPages: [Int] = []
        var loads: Int { lock.withLock { _loads } }
        var imageDecodes: Int { lock.withLock { _images.count } }
        var pdfPagesRendered: [Int] { lock.withLock { _pdfPages } }
        func load() { lock.withLock { _loads += 1 } }
        func decoded(_ data: Data) { lock.withLock { _images.append(data) } }
        func rendered(_ page: Int) { lock.withLock { _pdfPages.append(page) } }

        var decoder: PageDecoder {
            PageDecoder(image: { [self] in decoded($0); return PageDecoder.live.image($0) },
                        pdfPage: { [self] in rendered($1); return PageDecoder.live.pdfPage($0, $1) })
        }
    }

    /// Loads `items` the way the share sheet does: one at a time, told how many pictures are still wanted. Reading
    /// an item the sheet was told not to want is what the old loader did for every item.
    func load(_ items: [SharedPayload], counts: Counts) async -> [SharedPayload] {
        await ShareIntake.load(count: items.count) { index in
            .init(kind: .picture) { picturesLeft in
                guard picturesLeft > 0 else { return .skipped(1) }
                counts.load()
                return items[index]
            }
        }
    }

    @Test func loadingStopsAfterTenPicturesAndCountsTheRest() async throws {
        let counts = Counts()
        let payloads = await load(Array(repeating: .image(try png()), count: 25), counts: counts)
        #expect(counts.loads == 10)
        let batch = ShareIntake.make(payloads)
        #expect(batch.count == 10 && batch.skipped == 15)
        #expect(batch.notice == "Read the first 10; skipped 15.")
    }

    @Test func aPdfUsesOnePictureSlotPerPage() async throws {
        let counts = Counts()
        let payloads = await load([.pdf(try pdf(pages: 8)), .image(try png()), .image(try png()), .image(try png())], counts: counts)
        #expect(counts.loads == 3)   // the PDF, then two images; the third image sees no free slot
        let batch = ShareIntake.make(payloads)
        #expect(batch.count == 10 && batch.skipped == 1)
    }

    @Test func textStillLoadsWhenThePicturesAreFull() async throws {
        let image = try png()
        let texts = Counts()
        let payloads = await ShareIntake.load(count: 12) { index in
            .init(kind: index == 11 ? .text : .picture) { left in
                if index == 11 { texts.load(); return .text("好") }
                return left > 0 ? .image(image) : .skipped(1)
            }
        }
        #expect(texts.loads == 1)
        let batch = ShareIntake.make(payloads)
        #expect(batch.count == 11 && batch.skipped == 1)
    }

    @Test func aFiftyPagePdfRendersNothingUntilShownAndNeverPastPageTen() throws {
        let counts = Counts()
        let batch = ShareIntake.make([.pdf(try pdf(pages: 50))], decoder: counts.decoder)
        #expect(batch.count == 10 && batch.skipped == 40)
        #expect(counts.pdfPagesRendered.isEmpty)   // building the batch renders no page
        for index in 0..<batch.count { #expect(batch.source(at: index) != nil) }
        #expect(batch.source(at: 10) == nil)       // the other 40 cannot be reached
        #expect(counts.pdfPagesRendered == Array(0..<10))
    }

    @Test func aHugeImageDecodesAtTheBoundedSize() throws {
        let huge = try png(width: 6000, height: 4000)
        let batch = ShareIntake.make([.image(huge)])
        guard case .image(let image)? = batch.source(at: 0) else { Issue.record("decodes"); return }
        #expect(max(image.width, image.height) == UprightImage.defaultLongSide)
    }

    /// 20 photos: ten are read from the sharing app, none is decoded until shown, and only ten ever are.
    @Test func aTwentyPhotoShareReadsAndDecodesAtMostTen() async throws {
        let counts = Counts()
        let payloads = await load(Array(repeating: .image(try png(width: 4000, height: 3000)), count: 20), counts: counts)
        #expect(counts.loads == 10)
        let batch = ShareIntake.make(payloads, decoder: counts.decoder)
        #expect(counts.imageDecodes == 0)
        for index in 0..<batch.count { #expect(batch.source(at: index) != nil) }
        #expect(batch.source(at: 10) == nil)
        #expect(counts.imageDecodes == 10)
        #expect(batch.skipped == 10)
    }

    // MARK: A stuck item

    @Test func anItemThatNeverAnswersIsDeclinedAsTooSlowAndTheRestLoad() async throws {
        let image = try png()
        let payloads = await ShareIntake.load(count: 3, timeouts: .init(picture: .milliseconds(100))) { index in
            .init(kind: .picture) { _ in
                if index == 1 { await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in } }   // never resumes
                return .image(image)
            }
        }
        let batch = ShareIntake.make(payloads)
        #expect(batch.count == 2)
        #expect(batch.notice == ShareIntake.tooSlow)
        #expect(!(batch.notice ?? "").contains(ShareIntake.unsupported))
    }

    @Test func aPictureGetsTheLongerWaitAndTextTheShorterOne() async throws {
        let image = try png()
        let timeouts = ShareIntake.Timeouts(picture: .milliseconds(600), text: .milliseconds(100))
        // Both take 300 ms: inside a picture's wait, past a text's.
        let payloads = await ShareIntake.load(count: 2, timeouts: timeouts) { index in
            .init(kind: index == 0 ? .picture : .text) { _ in
                try? await Task.sleep(for: .milliseconds(300))
                return index == 0 ? .image(image) : .text("你好")
            }
        }
        let batch = ShareIntake.make(payloads)
        #expect(batch.count == 1)
        #expect(batch.notice == ShareIntake.tooSlow)
    }

    /// The kind is decided in one place from the type, so a PDF or an image gets the picture wait however it
    /// arrives (as the file itself or as a file link whose name gives the type), and everything else the text wait.
    @Test func aPdfOrImageIsAPictureWhateverWayItArrivesAndNothingElseIs() {
        #expect(ShareIntake.Kind(.pdf) == .picture)
        #expect(ShareIntake.Kind(UTType(filenameExtension: "pdf")) == .picture)    // a file link to a PDF
        #expect(ShareIntake.Kind(.png) == .picture && ShareIntake.Kind(.jpeg) == .picture && ShareIntake.Kind(.heic) == .picture)
        #expect(ShareIntake.Kind(UTType(filenameExtension: "jpg")) == .picture)
        #expect(ShareIntake.Kind(.plainText) == .text && ShareIntake.Kind(.url) == .text)
        #expect(ShareIntake.Kind(UTType(filenameExtension: "txt")) == .text)
        #expect(ShareIntake.Kind(nil) == .text)
    }

    @Test func anItemsKindIsDecidedFromItsProviderBeforeItIsLoaded() {
        let url = UTType.url.identifier, fileURL = UTType.fileURL.identifier
        // A file link registers only a URL type: its name says what it is.
        #expect(ShareIntake.Kind(typeIdentifiers: [fileURL], suggestedName: "Report.pdf") == .picture)
        #expect(ShareIntake.Kind(typeIdentifiers: [url], suggestedName: "scan.JPG") == .picture)
        #expect(ShareIntake.Kind(typeIdentifiers: [fileURL], suggestedName: "notes.txt") == .text)
        #expect(ShareIntake.Kind(typeIdentifiers: [fileURL], suggestedName: nil) == .text)
        #expect(ShareIntake.Kind(typeIdentifiers: [url], suggestedName: "page") == .text)
        // A registered picture type is a picture whatever the name.
        #expect(ShareIntake.Kind(typeIdentifiers: [UTType.png.identifier], suggestedName: nil) == .picture)
        #expect(ShareIntake.Kind(typeIdentifiers: [UTType.pdf.identifier, fileURL], suggestedName: "x") == .picture)
        #expect(ShareIntake.Kind(typeIdentifiers: [], suggestedName: nil) == .text)
    }

    @Test func theDefaultWaitsAreThirtySecondsForPicturesAndTenForText() {
        let timeouts = ShareIntake.Timeouts()
        #expect(timeouts.picture == .seconds(30) && timeouts.text == .seconds(10))
    }

    @Test func anAnswerAfterTheDeadlineIsDroppedWithoutResumingTwice() async throws {
        let image = try png()
        let payloads = await ShareIntake.load(count: 2, timeouts: .init(picture: .milliseconds(50))) { index in
            .init(kind: .picture) { _ in
                if index == 0 { try? await Task.sleep(for: .milliseconds(300)) }   // answers late
                return .image(image)
            }
        }
        try await Task.sleep(for: .milliseconds(400))   // the late answer arrives; a double resume would trap
        #expect(ShareIntake.make(payloads).count == 1)
    }

    // MARK: The first page does not wait for the rest

    @Test func progressReportsAfterEachItemSoThePageOneCanShowFirst() async throws {
        let image = try png()
        let seen = Seen()
        let payloads = await ShareIntake.load(count: 3, progress: { seen.add($0.count) }) { _ in .init(kind: .picture) { _ in .image(image) } }
        #expect(seen.counts == [1, 2, 3] && payloads.count == 3)
    }

    final class Seen: @unchecked Sendable {
        private let lock = NSLock()
        private var _counts: [Int] = []
        var counts: [Int] { lock.withLock { _counts } }
        func add(_ n: Int) { lock.withLock { _counts.append(n) } }
    }
}
