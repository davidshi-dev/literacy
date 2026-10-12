import Foundation

/// A bug or feature idea filed from inside the app (007-telemetry-logging US4).
public struct FeedbackReport: Codable, Identifiable, Hashable, Sendable {
    /// `word`: a wrongly read or split word, filed from the word sheet or To Learn (008-recognition-quality US3).
    public enum Kind: String, Codable, CaseIterable, Sendable { case bug, feature, word }

    public let id: UUID
    public var kind: Kind
    public var description: String
    public var expected: String?
    public let screen: String
    public let appVersion: String
    /// Recent telemetry at the moment the report was filed (007-telemetry-logging FR-008), replacing the
    /// free-text timings line this field used to be.
    public let telemetry: [TelemetrySnapshotEntry]?
    public let createdAt: Date
    /// Set for kind `word` (008-recognition-quality FR-012); absent in older reports.
    public var word: WordReport?
    /// The capture's passages when filed while one was showing (006-error-and-feature-reports FR-014). Cleared once the report is pulled.
    public var passages: [CapturedPassage]?
    /// `<id>.png` holds the capture's original screenshot (or a sighting's crop for a word report).
    public internal(set) var hasAttachment = false
    /// `<id>-translated.png` holds the translated view (006-error-and-feature-reports FR-005).
    public internal(set) var hasTranslatedView = false
    public internal(set) var pulled = false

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
        try write(report)
    }

    /// `add`, encoding the images as PNG first on a detached task, so a caller on the main actor
    /// never waits for the encoding (006-error-and-feature-reports FR-015).
    public func add(_ report: FeedbackReport, attachment: ReportImage?, translatedView: ReportImage?) async throws {
        try add(report, attachment: await attachment?.png(), translatedView: await translatedView?.png())
    }

    public func update(_ report: FeedbackReport) throws {
        try write(report)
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

    /// Marks reports listed in `pulled.json` as pulled and deletes their images.
    public func applyPulledManifest() throws {
        guard let data = try? Data(contentsOf: folder.appending(path: Self.pulledManifest)) else { return }
        let ids = Set(try JSONDecoder().decode([UUID].self, from: data))
        for var report in try all() where ids.contains(report.id) && !report.pulled {
            try? FileManager.default.removeItem(at: imageURL(report.id))
            try? FileManager.default.removeItem(at: translatedURL(report.id))
            report.hasAttachment = false
            report.hasTranslatedView = false
            report.passages = nil
            report.pulled = true
            try write(report)
        }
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
