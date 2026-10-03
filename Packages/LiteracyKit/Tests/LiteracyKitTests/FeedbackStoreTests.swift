import CoreGraphics
import Foundation
import Testing
@testable import LiteracyKit

struct FeedbackStoreTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "feedback-\(UUID().uuidString)")
    var store: FeedbackStore { FeedbackStore(folder: folder) }

    func report(_ text: String, at t: TimeInterval = 1_000, kind: FeedbackReport.Kind = .bug) -> FeedbackReport {
        FeedbackReport(kind: kind, description: text, expected: nil, screen: "To Learn",
                       appVersion: "0.1.0 (1)", telemetry: nil, createdAt: Date(timeIntervalSince1970: t))
    }

    @Test func addsAndListsNewestFirst() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.add(report("old", at: 1), attachment: nil)
        try store.add(report("new", at: 2), attachment: nil)
        #expect(try store.all().map(\.description) == ["new", "old"])
    }

    @Test func storesAttachmentAlongsideReport() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let r = report("crash")
        try store.add(r, attachment: Data([1, 2, 3]))
        let saved = try #require(try store.all().first)
        #expect(saved.hasAttachment)
        #expect(store.attachment(for: saved) == Data([1, 2, 3]))
    }

    let passage = CapturedPassage(
        text: "今天天气很好", translation: "The weather is nice today.", rejection: nil,
        words: [CapturedWord(text: "天气", readings: [Reading(pinyin: "tiān qì", pinyinPlain: "tianqi", definitions: ["weather"])])])

    /// Spec 006 FR-005, FR-014: the original, the translated view and the passages travel together.
    @Test func storesTheCapturesViewsAndPassages() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        var r = report("wrong")
        r.passages = [passage]
        try store.add(r, attachment: Data([1]), translatedView: Data([2]))

        let saved = try #require(try store.all().first)
        #expect(saved.hasAttachment && saved.hasTranslatedView)
        #expect(store.attachment(for: saved) == Data([1]))
        #expect(store.translatedView(for: saved) == Data([2]))
        #expect(saved.passages == [passage])
    }

    @Test func aReportWithoutTheNewFieldsStillDecodes() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.add(report("old"), attachment: nil)
        let json = try String(contentsOf: folder.appending(path: "\(try #require(try store.all().first).id.uuidString).json"), encoding: .utf8)
        #expect(!json.contains("passages"))
        #expect(try store.all().first?.passages == nil)
        #expect(try store.all().first?.hasTranslatedView == false)
    }

    @Test func deletingOrPullingRemovesBothImagesAndThePassages() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        var pulled = report("pulled"), deleted = report("deleted", at: 2)
        pulled.passages = [passage]
        deleted.passages = [passage]
        try store.add(pulled, attachment: Data([1]), translatedView: Data([2]))
        try store.add(deleted, attachment: Data([3]), translatedView: Data([4]))
        try JSONEncoder().encode([pulled.id]).write(to: folder.appending(path: FeedbackStore.pulledManifest))

        try store.applyPulledManifest()
        try store.delete(deleted)

        let saved = try #require(try store.all().first)
        #expect(saved.pulled && !saved.hasAttachment && !saved.hasTranslatedView && saved.passages == nil)
        #expect(store.translatedView(for: pulled) == nil)
        #expect(store.translatedView(for: deleted) == nil && store.attachment(for: deleted) == nil)
    }

    @Test func updatesAndDeletes() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        var r = report("typo")
        try store.add(r, attachment: Data([9]))
        r.description = "typo fixed"
        try store.update(r)
        #expect(try store.all().map(\.description) == ["typo fixed"])
        try store.delete(r)
        #expect(try store.all().isEmpty)
        #expect(store.attachment(for: r) == nil)
    }

    @Test func pulledManifestMarksReportsAndDeletesTheirImages() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let pulled = report("pulled"), kept = report("kept", at: 2)
        try store.add(pulled, attachment: Data([1]))
        try store.add(kept, attachment: Data([2]))
        try JSONEncoder().encode([pulled.id]).write(to: folder.appending(path: FeedbackStore.pulledManifest))

        try store.applyPulledManifest()

        let all = try store.all()
        #expect(all.first { $0.id == pulled.id }?.pulled == true)
        #expect(all.first { $0.id == pulled.id }?.hasAttachment == false)
        #expect(store.attachment(for: pulled) == nil)
        #expect(all.first { $0.id == kept.id }?.pulled == false)
        #expect(store.attachment(for: kept) == Data([2]))
    }

    @Test func missingFolderListsNothing() throws {
        #expect(try store.all().isEmpty)
        try store.applyPulledManifest()
    }

    // 008-recognition-quality US3: word reports.
    @Test func storesAWordReportWithItsImage() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let word = WordReport(mistake: .misread, word: "大气", passageText: "今天大气很好", split: ["今天", "大气", "很", "好"],
                              correctedText: "今天天气很好", correctedSplit: nil, note: "天 not 大",
                              numbers: PassageRecord(confidence: 0.5, relativeHeight: 1, characters: 6, kept: true, reason: nil),
                              languagePairID: "zh-Hans>en", source: .capture)
        var r = report("")
        r.kind = .word
        r.word = word
        try store.add(r, attachment: Data([7]))
        let saved = try #require(try store.all().first)
        #expect(saved.kind == .word)
        #expect(saved.word == word)
        #expect(store.attachment(for: saved) == Data([7]))
    }

    @Test func reportsWrittenBeforeWordReportsStillDecode() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.add(report("old bug"), attachment: nil)
        let json = try String(contentsOf: try #require(FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).first),
                              encoding: .utf8)
        #expect(!json.contains("\"word\""))
        #expect(try store.all().first?.word == nil)
    }
}

/// 006 FR-015: the images of a report are encoded when it is saved, and what is saved is the picture as it
/// was at the tap.
struct ReportImageTests {
    let pixels = TextImage.render([("好", CGPoint(x: 10, y: 10))], size: CGSize(width: 100, height: 100))

    @Test func encodesPixelsAsTheSamePNGAsCropPNG() async {
        #expect(await ReportImage.pixels(pixels).png() == Crop.png(pixels))
    }

    @Test func reEncodesStoredImageDataAsPNG() async throws {
        let jpeg = try Crop.jpeg(from: pixels, box: CGRect(x: 0, y: 0, width: 1, height: 1))
        #expect(await ReportImage.encoded(jpeg).png() == Crop.png(jpeg))
    }

    @MainActor @Test func savesEncodedImagesWithoutTheCallerEncoding() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "reports-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = FeedbackStore(folder: folder)
        let report = FeedbackReport(kind: .bug, description: "d", expected: nil, screen: "s", appVersion: "t", telemetry: nil)
        try await store.add(report, attachment: .pixels(pixels), translatedView: .pixels(pixels))
        let saved = try #require(try store.all().first)
        #expect(store.attachment(for: saved) == Crop.png(pixels))
        #expect(store.translatedView(for: saved) == Crop.png(pixels))
    }
}
