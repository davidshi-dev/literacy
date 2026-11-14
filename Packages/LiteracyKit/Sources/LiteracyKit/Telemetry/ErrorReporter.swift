import Foundation

/// Records a handled error for one language pair and app version (007-telemetry-logging). The one shape every
/// type that reports errors is given: capture, practice, the alarm, the word report and the widgets.
/// The entry holds the stage and the error's kind and code, never its description or any captured or typed text.
public struct ErrorReporter: Sendable {
    public let writer: TelemetryWriter
    public let languagePairID: String
    public let appVersion: String

    public init(writer: TelemetryWriter, languagePairID: String, appVersion: String) {
        self.writer = writer
        self.languagePairID = languagePairID
        self.appVersion = appVersion
    }

    public func record(_ error: Error, stage: String) {
        writer.record(TelemetryErrorEntry(stage: stage, error: error, languagePairID: languagePairID, appVersion: appVersion))
    }
}
