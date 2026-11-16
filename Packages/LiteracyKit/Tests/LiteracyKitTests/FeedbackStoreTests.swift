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

    @Test func filingAReportRecordsOneReportFiledEventWithItsKindAndAnEditRecordsNone() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let telemetry = TelemetryStore(folder: folder.appending(path: "t"))
        let writer = TelemetryWriter(store: telemetry)
        let store = FeedbackStore(folder: folder, events: .usage(writer: writer, appVersion: "1"))
        let filed = report("a", kind: .feature)
        try store.add(filed, attachment: nil)
        try store.update(filed)
        _ = await writer.recent(1)
        let usage = try telemetry.list(TelemetryUsageEntry.self)
        #expect(usage.map(\.name) == ["reportFiled"])
        #expect(usage.first?.values == ["kind": .choice("feature")])
        #expect(try telemetry.list(TelemetryErrorEntry.self).isEmpty)
    }

    @Test func theGroupStoreIsTheFeedbackFolderOfTheGroupContainerForEveryTarget() {
        #expect(FeedbackStore.group(container: folder).folder == folder.appending(path: "Feedback"))
    }

    @Test func adoptMovesEarlierAppReportsAndAttachmentsAndKeepsWhatIsThere() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let old = FeedbackStore(folder: folder.appending(path: "old"))
        let new = FeedbackStore(folder: folder.appending(path: "new"))
        let a = report("a", at: 1), b = report("b", at: 2)
        try old.add(a, attachment: Data([1]))
        try old.add(b, attachment: nil)
        try new.add(b, attachment: nil)
        new.adopt(from: old.folder)
        #expect(Set(try new.all().map(\.id)) == [a.id, b.id])
        #expect(new.attachment(for: a) == Data([1]))
        new.adopt(from: new.folder)
        #expect(try new.all().count == 2)
    }

    @Test func storesAttachmentAlongsideReport() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let r = report("crash")
        try store.add(r, attachment: Data([1, 2, 3]))
        let saved = try #require(try store.all().first)
        #expect(saved.hasAttachment)
        #expect(store.attachment(for: saved) == Data([1, 2, 3]))
    }

    // The server takes 2,000 characters a typed field and 20 telemetry lines (006-error-and-feature-reports, Story 3).

    @Test func descriptionAndExpectedAreCutAt2000Characters() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        // A family emoji is one Character but eleven UTF-16 units: the cap counts Characters, as the server does.
        let family = "👨‍👩‍👧‍👦"
        var r = report(String(repeating: family, count: 2_001))
        r.expected = String(repeating: "字", count: 2_500)
        try store.add(r, attachment: nil)
        let saved = try #require(try store.all().first)
        #expect(saved.description == String(repeating: family, count: 2_000))
        #expect(saved.expected?.count == 2_000)
        #expect(report("x").description == "x")
    }

    @Test func aReportAtTheLimitIsKeptWhole() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let text = String(repeating: "a", count: FeedbackReport.textLimit)
        try store.add(report(text), attachment: nil)
        #expect(try store.all().first?.description == text)
    }

    @Test func aWordNoteIsCutAt2000Characters() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        var r = report("Reading/meaning: 日", kind: .word)
        r.word = WordReport(mistake: .meaning, words: ["日"], passageText: "日", split: ["日"],
                            note: String(repeating: "n", count: 2_100), languagePairID: "zh-Hans-en", source: .toLearn)
        try store.add(r, attachment: nil)
        #expect(try store.all().first?.word?.note?.count == 2_000)
    }

    @Test func onlyTheNewest20TelemetryLinesAreKept() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        // Newest first, as TelemetryStore.recent returns them.
        let lines = (0..<25).map { TelemetrySnapshotEntry(createdAt: Date(timeIntervalSince1970: Double(100 - $0)), summary: "line \($0)") }
        var r = report("x")
        r.telemetry = lines
        try store.add(r, attachment: nil)
        let kept = try #require(try store.all().first?.telemetry)
        #expect(kept.map(\.summary) == (0..<20).map { "line \($0)" })
    }

    @Test func anEditIsCutToo() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try store.add(report("short"), attachment: nil)
        var edited = try #require(try store.all().first)
        edited.description = String(repeating: "b", count: 2_300)
        try store.update(edited)
        #expect(try store.all().first?.description.count == 2_000)
    }

    @Test func anOldLongReportIsKeptWholeUntilItIsSentOrEdited() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var long = report("x")
        long.description = String(repeating: "c", count: 3_000)   // as an older version could have saved it
        try JSONEncoder.iso8601(pretty: true).encode(long).write(to: folder.appending(path: "\(long.id.uuidString).json"))
        let read = try #require(try store.all().first)
        #expect(read.description.count == 3_000)
        try store.markFailed(read.id, reason: "r")   // a state change must not cut it
        try store.retry(read.id)
        #expect(try store.all().first?.description.count == 3_000)
        #expect(read.limited().description.count == 2_000)
    }

    @Test func savingAnUnchangedReportLeavesAnOldLongFailedOneAsItWas() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var long = report("x")
        long.description = String(repeating: "c", count: 3_000)
        long.failed = "too large"
        try JSONEncoder.iso8601(pretty: true).encode(long).write(to: folder.appending(path: "\(long.id.uuidString).json"))
        let opened = try #require(try store.all().first)
        #expect(try store.saveEdit(opened, from: opened) == false)
        let kept = try #require(try store.all().first)
        #expect(kept.description.count == 3_000 && kept.failed == "too large")
        var edited = opened
        edited.description = String(repeating: "d", count: 3_000)
        #expect(try store.saveEdit(edited, from: opened))
        let saved = try #require(try store.all().first)
        #expect(saved.description.count == 2_000 && saved.failed == nil)
    }

    let passage = CapturedPassage(
        text: "今天天气很好", translation: "The weather is nice today.", rejection: nil,
        words: [CapturedWord(text: "天气", readings: [Reading(pinyin: "tiān qì", pinyinPlain: "tianqi", definitions: ["weather"])])])

    /// The original, the translated view and the passages travel together.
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

    @Test func deletingOrSendingRemovesBothImagesAndThePassages() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        var sentReport = report("sent"), deleted = report("deleted", at: 2)
        sentReport.passages = [passage]
        deleted.passages = [passage]
        try store.add(sentReport, attachment: Data([1]), translatedView: Data([2]))
        try store.add(deleted, attachment: Data([3]), translatedView: Data([4]))
        try store.markSent([sentReport.id])
        try store.delete(deleted)

        let saved = try #require(try store.all().first)
        #expect(saved.sent && !saved.hasAttachment && !saved.hasTranslatedView && saved.passages == nil)
        #expect(store.translatedView(for: sentReport) == nil)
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

    @Test func missingFolderListsNothing() throws {
        #expect(try store.all().isEmpty)
    }

    @Test func aLeftoverPulledManifestAndAnUnreadableFileNeverHideTheReports() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let r = report("kept")
        try store.add(r, attachment: nil)
        try JSONEncoder().encode([UUID()]).write(to: folder.appending(path: "pulled.json"))
        try Data("not json".utf8).write(to: folder.appending(path: "\(UUID().uuidString).json"))
        #expect(try store.all().map(\.id) == [r.id])
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "pulled.json").path))
        try store.markSent([r.id])
        #expect(try store.all().first?.sent == true)
    }

    // Word reports.
    @Test func storesAWordReportWithItsImage() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let word = WordReport(mistake: .misread, words: ["大气"], passageText: "今天大气很好", split: ["今天", "大气", "很", "好"],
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

/// Delivery states (006-error-and-feature-reports Story 3): waiting, sent, failed.
extension FeedbackStoreTests {
    @Test func markSentDeletesImagesAndContentButKeepsKindDescriptionAndDate() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        var r = report("crash", at: 5, kind: .feature)
        r.passages = [passage]
        let withTelemetry = FeedbackReport(id: r.id, kind: .feature, description: "crash", expected: "fine", screen: "To Learn",
                                           appVersion: "1", telemetry: [TelemetrySnapshotEntry(createdAt: .now, summary: "s")],
                                           createdAt: r.createdAt)
        var filed = withTelemetry
        filed.passages = [passage]
        try store.add(filed, attachment: Data([1]), translatedView: Data([2]))

        try store.markSent([filed.id])

        let saved = try #require(try store.all().first)
        #expect(saved.sent && !saved.hasAttachment && !saved.hasTranslatedView)
        #expect(saved.passages == nil && saved.telemetry == nil)
        #expect(saved.kind == .feature && saved.description == "crash" && saved.createdAt == r.createdAt)
        #expect(store.attachment(for: saved) == nil && store.translatedView(for: saved) == nil)
    }

    @Test func aReportStoredWithThePulledKeyReadsAsSent() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let r = report("old")
        try store.add(r, attachment: nil)
        let url = folder.appending(path: "\(r.id.uuidString).json")
        let legacy = try String(contentsOf: url, encoding: .utf8).replacingOccurrences(of: "\"sent\" : false", with: "\"pulled\" : true")
        try legacy.write(to: url, atomically: true, encoding: .utf8)
        #expect(try store.all().first?.sent == true)
    }

    @Test func unsentListsWaitingReportsOldestFirstAndSkipsSentAndFailed() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let a = report("a", at: 3), b = report("b", at: 1), c = report("c", at: 2), d = report("d", at: 4)
        for r in [a, b, c, d] { try store.add(r, attachment: nil) }
        try store.markSent([c.id])
        try store.markFailed(d.id, reason: "body over 25 MB")
        #expect(try store.unsent().map(\.description) == ["b", "a"])
    }

    @Test func aFailedReportKeepsItsReasonUntilRetriedOrEdited() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        var r = report("big")
        try store.add(r, attachment: Data([1]))
        try store.markFailed(r.id, reason: "body over 25 MB")
        #expect(try store.all().first?.failed == "body over 25 MB")
        #expect(try store.unsent().isEmpty)

        try store.retry(r.id)
        #expect(try store.all().first?.failed == nil)
        #expect(try store.unsent().count == 1)

        try store.markFailed(r.id, reason: "again")
        r.description = "smaller"
        try store.update(r)
        #expect(try store.all().first?.failed == nil)
        #expect(try store.unsent().map(\.description) == ["smaller"])
    }

    @Test func markSentClearsAFailure() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let r = report("r")
        try store.add(r, attachment: nil)
        try store.markFailed(r.id, reason: "x")
        try store.markSent([r.id])
        let saved = try #require(try store.all().first)
        #expect(saved.sent && saved.failed == nil)
    }
}

/// The images of a report are encoded when it is saved, and what is saved is the picture as it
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
