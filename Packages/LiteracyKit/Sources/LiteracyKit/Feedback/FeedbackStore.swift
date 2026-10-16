import Foundation

/// A bug or feature idea filed from inside the app.
public struct FeedbackReport: Codable, Identifiable, Hashable, Sendable {
    /// `word`: a wrongly read or split word, filed from the word sheet or To Learn.
    public enum Kind: String, Codable, CaseIterable, Sendable { case bug, feature, word }

    public let id: UUID
    public var kind: Kind
    public var description: String
    public var expected: String?
    public let screen: String
    public let appVersion: String
    /// Recent telemetry at the moment the report was filed, replacing the
    /// free-text timings line this field used to be.
    public internal(set) var telemetry: [TelemetrySnapshotEntry]?
    public let createdAt: Date
    /// Set for kind `word`; absent in older reports.
    public var word: WordReport?
    /// The capture's passages when filed while one was showing. Cleared once the report is sent.
    public var passages: [CapturedPassage]?
    /// `<id>.png` holds the capture's original screenshot (or a sighting's crop for a word report).
    public internal(set) var hasAttachment = false
    /// `<id>-translated.png` holds the translated view.
    public internal(set) var hasTranslatedView = false
    /// The server has the report (or the wired pull copied it); its images, passages and telemetry are gone from
    /// the phone and its kind, description and date remain.
    public internal(set) var sent = false
    /// The server's reason when it refused the report; cleared by a retry or an edit.
    public internal(set) var failed: String?

    /// The server takes at most this many Characters (as `String.count` counts them) in the description, the
    /// expected result and a word report's note, and at most `telemetryLimit` telemetry lines.
    public static let textLimit = 2_000
    public static let telemetryLimit = 20

    public init(id: UUID = UUID(), kind: Kind, description: String, expected: String?, screen: String,
                appVersion: String, telemetry: [TelemetrySnapshotEntry]?, createdAt: Date = .now) {
        self.id = id
        self.kind = kind
        self.description = description
        self.expected = expected
        self.screen = screen
        self.appVersion = appVersion
        self.telemetry = telemetry
        self.createdAt = createdAt
    }

    /// `sent` was stored as `pulled` before delivery to the server; both read as sent.
    private enum LegacyKeys: String, CodingKey { case pulled }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        kind = try c.decode(Kind.self, forKey: .kind)
        description = try c.decode(String.self, forKey: .description)
        expected = try c.decodeIfPresent(String.self, forKey: .expected)
        screen = try c.decode(String.self, forKey: .screen)
        appVersion = try c.decode(String.self, forKey: .appVersion)
        telemetry = try c.decodeIfPresent([TelemetrySnapshotEntry].self, forKey: .telemetry)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        word = try c.decodeIfPresent(WordReport.self, forKey: .word)
        passages = try c.decodeIfPresent([CapturedPassage].self, forKey: .passages)
        hasAttachment = try c.decodeIfPresent(Bool.self, forKey: .hasAttachment) ?? false
        hasTranslatedView = try c.decodeIfPresent(Bool.self, forKey: .hasTranslatedView) ?? false
        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        sent = try c.decodeIfPresent(Bool.self, forKey: .sent)
            ?? legacy.decodeIfPresent(Bool.self, forKey: .pulled) ?? false
        failed = try c.decodeIfPresent(String.self, forKey: .failed)
    }

    /// True when a typed field or the telemetry is over what the server takes. Only an older version could have stored
    /// such a report; it is kept whole on the phone and cut when sent (or when the owner saves an edit).
    public var isOverLimit: Bool {
        description.count > Self.textLimit || (expected?.count ?? 0) > Self.textLimit
            || (word?.note?.count ?? 0) > Self.textLimit || (telemetry?.count ?? 0) > Self.telemetryLimit
    }

    /// A copy with the typed fields cut to `textLimit` Characters and the telemetry to its newest `telemetryLimit`
    /// lines (it is stored newest first). This is what is uploaded and what an edit saves.
    public func limited() -> FeedbackReport {
        var r = self
        r.description = String(description.prefix(Self.textLimit))
        r.expected = expected.map { String($0.prefix(Self.textLimit)) }
        r.telemetry = telemetry.map { Array($0.prefix(Self.telemetryLimit)) }
        if var w = r.word, let note = w.note {
            w.note = String(note.prefix(Self.textLimit))
            r.word = w
        }
        return r
    }
}

/// Reports as `<id>.json` (+ optional `<id>.png`) in one folder, which
/// `tools/pull_feedback.sh` copies off the device. The script writes back `pulled.json`
/// (an array of ids) so the app can delete pulled images.
public struct FeedbackStore: Sendable {
    public static let pulledManifest = "pulled.json"
    public let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    /// `Documents/Feedback` in the app container.
    public static var app: FeedbackStore {
        FeedbackStore(folder: URL.documentsDirectory.appending(path: "Feedback"))
    }

    public func add(_ report: FeedbackReport, attachment: Data?, translatedView: Data? = nil) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var report = report
        if let attachment {
            try attachment.write(to: imageURL(report.id), options: .atomic)
            report.hasAttachment = true
        }
        if let translatedView {
            try translatedView.write(to: translatedURL(report.id), options: .atomic)
            report.hasTranslatedView = true
        }
        try write(report.limited())
    }

    /// `add`, encoding the images as PNG first on a detached task, so a caller on the main actor
    /// never waits for the encoding.
    public func add(_ report: FeedbackReport, attachment: ReportImage?, translatedView: ReportImage?) async throws {
        try add(report, attachment: await attachment?.png(), translatedView: await translatedView?.png())
    }

    /// Saves an edit. An edited report is sent again, so a failure is cleared.
    public func update(_ report: FeedbackReport) throws {
        var report = report
        report.failed = nil
        try write(report.limited())
    }

    public func delete(_ report: FeedbackReport) throws {
        try? FileManager.default.removeItem(at: imageURL(report.id))
        try? FileManager.default.removeItem(at: translatedURL(report.id))
        try FileManager.default.removeItem(at: jsonURL(report.id))
    }

    /// Newest first.
    public func all() throws -> [FeedbackReport] {
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else {
            return []
        }
        let decoder = JSONDecoder.feedback
        return try files
            .filter { $0.pathExtension == "json" && $0.lastPathComponent != Self.pulledManifest }
            .map { try decoder.decode(FeedbackReport.self, from: Data(contentsOf: $0)) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    public func attachment(for report: FeedbackReport) -> Data? {
        try? Data(contentsOf: imageURL(report.id))
    }

    public func translatedView(for report: FeedbackReport) -> Data? {
        try? Data(contentsOf: translatedURL(report.id))
    }

    /// The server confirmed these reports (or the wired pull copied them): their images, passages and telemetry are
    /// deleted from the phone and they are marked sent. A failure is cleared.
    public func markSent(_ ids: [UUID]) throws {
        let wanted = Set(ids)
        for var report in try all() where wanted.contains(report.id) && !report.sent {
            try? FileManager.default.removeItem(at: imageURL(report.id))
            try? FileManager.default.removeItem(at: translatedURL(report.id))
            report.hasAttachment = false
            report.hasTranslatedView = false
            report.passages = nil
            report.telemetry = nil
            report.sent = true
            report.failed = nil
            try write(report)
        }
    }

    /// Reports still to send, oldest first. A failed report waits for a retry or an edit.
    public func unsent() throws -> [FeedbackReport] {
        try all().filter { !$0.sent && $0.failed == nil }.sorted { $0.createdAt < $1.createdAt }
    }

    /// The server refused the report; it is not sent again until `retry` or an edit.
    public func markFailed(_ id: UUID, reason: String) throws {
        guard var report = try all().first(where: { $0.id == id }), !report.sent else { return }
        report.failed = reason
        try write(report)
    }

    public func retry(_ id: UUID) throws {
        guard var report = try all().first(where: { $0.id == id }), report.failed != nil else { return }
        report.failed = nil
        try write(report)
    }

    /// Marks reports listed in `pulled.json` as sent, as the wired pull tool reports them copied.
    public func applyPulledManifest() throws {
        guard let data = try? Data(contentsOf: folder.appending(path: Self.pulledManifest)) else { return }
        try markSent(try JSONDecoder().decode([UUID].self, from: data))
    }

    private func write(_ report: FeedbackReport) throws {
        try JSONEncoder.feedback.encode(report).write(to: jsonURL(report.id), options: .atomic)
    }

    private func jsonURL(_ id: UUID) -> URL { folder.appending(path: "\(id.uuidString).json") }
    private func imageURL(_ id: UUID) -> URL { folder.appending(path: "\(id.uuidString).png") }
    private func translatedURL(_ id: UUID) -> URL { folder.appending(path: "\(id.uuidString)-translated.png") }
}

extension JSONEncoder {
    static var feedback: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }
}

extension JSONDecoder {
    static var feedback: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
