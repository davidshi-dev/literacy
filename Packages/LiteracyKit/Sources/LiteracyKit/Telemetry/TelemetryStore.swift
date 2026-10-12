import Foundation

/// Events, errors and benchmarks as `<id>.event.json` / `<id>.error.json` / `<id>.benchmark.json`
/// in one folder, which `tools/pull_telemetry.sh` copies off the device (007-telemetry-logging). Writes are
/// atomic file writes; recording an event again with the same id replaces it, so a capture can
/// be saved after every step and a crash mid-capture still leaves its trail (FR-003).
///
/// Writing never evicts: `maintain` caps storage (FR-007) and is run while the app is open but
/// not capturing, so a capture never pays for cleanup (SC-003).
public struct TelemetryStore: Sendable {
    public static let eventCap = 500
    public static let errorCap = 200
    public static let benchmarkCap = 50

    public let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    /// `Documents/Telemetry` in the app container.
    public static var app: TelemetryStore {
        TelemetryStore(folder: URL.documentsDirectory.appending(path: "Telemetry"))
    }

    /// `Telemetry` in the App Group container: where the share extension writes (002-viewing-capture), so the app
    /// can trim it and `tools/pull_telemetry.sh` can pull it. Falls back to the process's own folder when the
    /// group isn't entitled.
    public static var group: TelemetryStore {
        let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id) ?? .documentsDirectory
        return TelemetryStore(folder: root.appending(path: "Telemetry"))
    }

    public func record(_ event: TelemetryEvent) throws {
        try write(event, id: event.id, kind: .event)
    }

    public func record(_ error: TelemetryErrorEntry) throws {
        try write(error, id: error.id, kind: .error)
    }

    public func record(_ benchmark: TelemetryBenchmark) throws {
        try write(benchmark, id: benchmark.id, kind: .benchmark)
    }

    /// Newest first.
    public func events() throws -> [TelemetryEvent] {
        decodeAll(.event, as: TelemetryEvent.self).sorted { $0.createdAt > $1.createdAt }
    }

    /// Newest first.
    public func errors() throws -> [TelemetryErrorEntry] {
        decodeAll(.error, as: TelemetryErrorEntry.self).sorted { $0.createdAt > $1.createdAt }
    }

    /// Newest first.
    public func benchmarks() throws -> [TelemetryBenchmark] {
        decodeAll(.benchmark, as: TelemetryBenchmark.self).sorted { $0.createdAt > $1.createdAt }
    }

    /// The newest `limit` events and errors combined, newest first — for attaching to a
    /// Feedback report (007-telemetry-logging FR-008). Picks the files by modification date and decodes only
    /// those, so it costs the same with 700 files stored as with 10 (FR-023).
    public func recent(_ limit: Int) throws -> [TelemetrySnapshotEntry] {
        let newest = (dated(.event).map { ($0.url, $0.date, Kind.event) } + dated(.error).map { ($0.url, $0.date, Kind.error) })
            .sorted { $0.1 > $1.1 }.prefix(limit)
        let decoder = JSONDecoder.telemetry
        let snapshots = newest.compactMap { url, _, kind -> TelemetrySnapshotEntry? in
            guard let data = try? Data(contentsOf: url) else { return nil }
            switch kind {
            case .event: return (try? decoder.decode(TelemetryEvent.self, from: data)).map(TelemetrySnapshotEntry.init)
            case .error: return (try? decoder.decode(TelemetryErrorEntry.self, from: data)).map(TelemetrySnapshotEntry.init)
            case .benchmark: return nil
            }
        }
        return snapshots.sorted { $0.createdAt > $1.createdAt }
    }

    /// Marks captures left `inProgress` by an earlier launch as `interrupted`, then deletes the
    /// oldest files of each kind beyond its cap. Oldest is by file date, so no file is decoded
    /// except the few in-progress ones.
    public func maintain(currentSession: UUID) {
        for var event in decodeAll(.event, as: TelemetryEvent.self)
        where event.outcome == .inProgress && event.session != currentSession {
            event.outcome = .interrupted
            try? record(event)
        }
        trim(.event, cap: Self.eventCap)
        trim(.error, cap: Self.errorCap)
        trim(.benchmark, cap: Self.benchmarkCap)
    }

    enum Kind: String { case event, error, benchmark }

    private func url(_ id: UUID, _ kind: Kind) -> URL {
        folder.appending(path: "\(id.uuidString).\(kind.rawValue).json")
    }

    private func write(_ value: some Encodable, id: UUID, kind: Kind) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder.telemetry.encode(value).write(to: url(id, kind), options: .atomic)
    }

    private func files(_ kind: Kind, keys: [URLResourceKey]? = nil) -> [URL] {
        let suffix = ".\(kind.rawValue).json"
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
        return all.filter { $0.lastPathComponent.hasSuffix(suffix) }
    }

    private func decodeAll<T: Decodable>(_ kind: Kind, as type: T.Type) -> [T] {
        let decoder = JSONDecoder.telemetry
        // Files from an older format fail to decode and are skipped; `maintain` ages them out.
        return files(kind).compactMap { try? decoder.decode(T.self, from: Data(contentsOf: $0)) }
    }

    private func dated(_ kind: Kind) -> [(url: URL, date: Date)] {
        files(kind, keys: [.contentModificationDateKey]).map { url in
            (url, (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast)
        }
    }

    /// Deletes the oldest files of one kind (by modification date) until at most `cap` remain.
    private func trim(_ kind: Kind, cap: Int) {
        let matching = dated(kind)
        guard matching.count > cap else { return }
        for (url, _) in matching.sorted(by: { $0.date < $1.date }).prefix(matching.count - cap) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}

/// Writes telemetry off the caller's thread, in the order it was handed over, and swallows
/// failures (FR-004): telemetry must never slow or break a capture.
public final class TelemetryWriter: Sendable {
    public static let app = TelemetryWriter(store: .app)
    public static let group = TelemetryWriter(store: .group)

    public let store: TelemetryStore
    /// This launch; see `TelemetryStore.maintain`.
    public let session = UUID()
    private let queue = DispatchQueue(label: "com.davidshi.literacy.telemetry", qos: .utility)

    public init(store: TelemetryStore) {
        self.store = store
    }

    public func record(_ event: TelemetryEvent) { queue.async { [store] in try? store.record(event) } }
    public func record(_ error: TelemetryErrorEntry) { queue.async { [store] in try? store.record(error) } }
    public func record(_ benchmark: TelemetryBenchmark) { queue.async { [store] in try? store.record(benchmark) } }

    /// See `TelemetryStore.maintain`. Queued behind any pending writes.
    public func maintain() {
        queue.async { [store, session] in store.maintain(currentSession: session) }
    }

    /// `TelemetryStore.recent`, read after every write handed over so far is on disk, without blocking the
    /// caller: a report includes the capture that just finished and the UI thread never waits (007 FR-023).
    public func recent(_ limit: Int) async -> [TelemetrySnapshotEntry] {
        await withCheckedContinuation { continuation in
            queue.async { [store] in continuation.resume(returning: (try? store.recent(limit)) ?? []) }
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
