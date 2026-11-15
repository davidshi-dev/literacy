import Foundation

/// Records declared events (007-telemetry-logging, Story 6). One call names the event and gives its values; the
/// time, install id and app version are added. Checking is a dictionary lookup on the caller's thread and the write
/// goes through `TelemetryWriter`'s queue, so the caller never waits and a failure is swallowed. An event that does
/// not match its declaration is dropped whole and one error event names `declaration.field`.
public struct EventRecorder: Sendable {
    private let writer: TelemetryWriter
    private let declarations: [String: EventDeclaration]
    private let installID: UUID
    private let appVersion: String

    public init(writer: TelemetryWriter, declarations: [EventDeclaration], installID: UUID, appVersion: String) {
        self.writer = writer
        self.declarations = Dictionary(declarations.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        self.installID = installID
        self.appVersion = appVersion
    }

    public func record(_ name: String, _ values: [String: EventValue] = [:]) {
        guard let declaration = declarations[name] else { return drop(naming: name) }
        if let bad = declaration.firstMismatch(values) { return drop(naming: bad) }
        writer.record(TelemetryUsageEntry(id: UUID(), createdAt: .now, name: name, installID: installID,
                                          appVersion: appVersion, values: values))
    }

    private func drop(naming what: String) {
        writer.record(TelemetryErrorEntry(stage: "event", message: what, languagePairID: "", appVersion: appVersion))
    }
}
