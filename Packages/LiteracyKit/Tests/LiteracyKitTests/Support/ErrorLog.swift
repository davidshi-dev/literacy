import Foundation
import SwiftData
@testable import LiteracyKit

/// Where a test's handled errors go: a writer over a folder of its own, as `CaptureTelemetry` is given one.
struct ErrorLog {
    let telemetry = TelemetryStore(folder: FileManager.default.temporaryDirectory.appending(path: "ErrorLog-\(UUID().uuidString)"))
    let writer: TelemetryWriter
    let reporter: ErrorReporter

    init(languagePairID: String = "zh-Hans>en", appVersion: String = "1.2") {
        writer = TelemetryWriter(store: telemetry)
        reporter = ErrorReporter(writer: writer, languagePairID: languagePairID, appVersion: appVersion)
    }

    /// The errors written so far, oldest first, once the writer has put them on disk.
    func recorded() async throws -> [TelemetryErrorEntry] {
        _ = await writer.recent(1)
        return try telemetry.list(TelemetryErrorEntry.self).reversed()
    }
}

extension ErrorReporter {
    /// For a test that doesn't look at errors.
    static var test: ErrorReporter { ErrorLog().reporter }
}

extension VocabularyStore {
    /// The store file at `url` opened so that every write fails, for the handled-error paths.
    static func readOnly(at url: URL) throws -> VocabularyStore {
        try VocabularyStore(ModelConfiguration(storeName, schema: schema, url: url, allowsSave: false))
    }
}
