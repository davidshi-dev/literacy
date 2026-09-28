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
}
