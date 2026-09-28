import Foundation

/// Events and errors as `<id>.event.json` / `<id>.error.json` in one folder, which
/// `tools/pull_telemetry.sh` copies off the device (spec 006). Capped by count; `record` evicts
/// the oldest of that kind first once over cap (R2/FR-007), so storage never grows unbounded
/// between pulls. Writes are synchronous atomic file writes, so an entry that has returned from
/// `record` is durable even if the app is force-quit immediately after (FR-003).
public struct TelemetryStore: Sendable {
    public static let eventCap = 500
    public static let errorCap = 200

    public let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    /// `Documents/Telemetry` in the app container.
    public static var app: TelemetryStore {
        TelemetryStore(folder: URL.documentsDirectory.appending(path: "Telemetry"))
    }

    public func record(_ event: TelemetryEvent) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder.telemetry.encode(event).write(to: eventURL(event.id), options: .atomic)
        try evictOverCap(suffix: ".event.json", cap: Self.eventCap)
    }

    public func record(_ error: TelemetryErrorEntry) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder.telemetry.encode(error).write(to: errorURL(error.id), options: .atomic)
        try evictOverCap(suffix: ".error.json", cap: Self.errorCap)
    }

    /// Newest first.
    public func events() throws -> [TelemetryEvent] {
        try decodeAll(suffix: ".event.json", as: TelemetryEvent.self).sorted { $0.createdAt > $1.createdAt }
    }

    /// Newest first.
    public func errors() throws -> [TelemetryErrorEntry] {
        try decodeAll(suffix: ".error.json", as: TelemetryErrorEntry.self).sorted { $0.createdAt > $1.createdAt }
    }

    /// The newest `limit` events and errors combined, newest first — for attaching to a
    /// Feedback report (spec 006 FR-008).
    public func recent(_ limit: Int) throws -> [TelemetrySnapshotEntry] {
        let snapshots = try events().map { TelemetrySnapshotEntry($0) } + errors().map { TelemetrySnapshotEntry($0) }
        return Array(snapshots.sorted { $0.createdAt > $1.createdAt }.prefix(limit))
    }

    private func eventURL(_ id: UUID) -> URL { folder.appending(path: "\(id.uuidString).event.json") }
    private func errorURL(_ id: UUID) -> URL { folder.appending(path: "\(id.uuidString).error.json") }

    private func decodeAll<T: Decodable>(suffix: String, as type: T.Type) throws -> [T] {
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else {
            return []
        }
        let decoder = JSONDecoder.telemetry
        return files.filter { $0.lastPathComponent.hasSuffix(suffix) }
            .compactMap { try? decoder.decode(T.self, from: Data(contentsOf: $0)) }
    }

    private struct Stamp: Decodable { let createdAt: Date }

    /// Deletes the oldest files of one kind (by their own `createdAt`) until at most `cap` remain.
    private func evictOverCap(suffix: String, cap: Int) throws {
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return }
        let matching = files.filter { $0.lastPathComponent.hasSuffix(suffix) }
        guard matching.count > cap else { return }
        let decoder = JSONDecoder.telemetry
        let dated = matching.map { url -> (URL, Date) in
            let date = (try? decoder.decode(Stamp.self, from: Data(contentsOf: url)))?.createdAt ?? .distantPast
            return (url, date)
        }
        let oldestFirst = dated.sorted { $0.1 < $1.1 }
        for (url, _) in oldestFirst.prefix(matching.count - cap) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}

extension JSONEncoder {
    static var telemetry: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }
}

extension JSONDecoder {
    static var telemetry: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
