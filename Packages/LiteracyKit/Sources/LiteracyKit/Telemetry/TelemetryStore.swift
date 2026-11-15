import Foundation
import os

/// Events, errors and benchmarks as `<id>.event.json` / `<id>.error.json` / `<id>.benchmark.json`
/// in one folder, which `tools/pull_telemetry.sh` copies off the device (007-telemetry-logging). Writes are
/// atomic file writes; recording an event again with the same id replaces it, so a capture can
/// be saved after every step and a crash mid-capture still leaves its trail.
///
/// Writing never evicts: `maintain` caps storage and is run while the app is open but
/// not capturing, so a capture never pays for cleanup.
///
/// Delivery to the server (007-telemetry-logging): a file's folder is its sent state. Unsent files stay in
/// `folder`; once the server confirms one it moves to `Sent/`, and one the server will never accept moves to
/// `Rejected/`. Nothing is rewritten, so a crash mid-send leaves the file unsent and it is sent again.
public struct TelemetryStore: Sendable {
    public static let eventCap = 500
    public static let errorCap = 200
    public static let benchmarkCap = 50
    public static let usageCap = 500

    public let folder: URL
    /// True in a build with a server to send to: unsent files are then never evicted. Without one (tests, a
    /// fresh clone) every file is capped as before, so telemetry never grows without bound.
    public let delivering: Bool

    public init(folder: URL, delivering: Bool = false) {
        self.folder = folder
        self.delivering = delivering
    }

    private var sentFolder: URL { folder.appending(path: "Sent") }
    private var rejectedFolder: URL { folder.appending(path: "Rejected") }

    /// `Documents/Telemetry` in the app container.
    public static var app: TelemetryStore {
        TelemetryStore(folder: URL.documentsDirectory.appending(path: "Telemetry"), delivering: InstallIdentity.main.server != nil)
    }

    /// `Telemetry` in the App Group container: where the share extension writes (002-viewing-capture), so the app
    /// can trim it and `tools/pull_telemetry.sh` can pull it. Falls back to the process's own folder when the
    /// group isn't entitled.
    public static var group: TelemetryStore {
        TelemetryStore(folder: (AppGroup.container ?? .documentsDirectory).appending(path: "Telemetry"),
                       delivering: InstallIdentity.main.server != nil)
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

    public func record(_ usage: TelemetryUsageEntry) throws {
        try write(usage, id: usage.id, kind: .usage)
    }

    /// Newest first.
    public func usage() throws -> [TelemetryUsageEntry] {
        decodeAll(.usage, as: TelemetryUsageEntry.self).sorted { $0.createdAt > $1.createdAt }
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
    /// Feedback report. Picks the files by modification date and decodes only
    /// those, so it costs the same with 700 files stored as with 10.
    public func recent(_ limit: Int) throws -> [TelemetrySnapshotEntry] {
        let newest = [folder, sentFolder, rejectedFolder].flatMap { dir in
            dated(.event, in: dir).map { ($0.url, $0.date, Kind.event) } + dated(.error, in: dir).map { ($0.url, $0.date, Kind.error) }
        }.sorted { $0.1 > $1.1 }.prefix(limit)
        let decoder = JSONDecoder.iso8601
        let snapshots = newest.compactMap { url, _, kind -> TelemetrySnapshotEntry? in
            guard let data = try? Data(contentsOf: url) else { return nil }
            switch kind {
            case .event: return (try? decoder.decode(TelemetryEvent.self, from: data)).map(TelemetrySnapshotEntry.init)
            case .error: return (try? decoder.decode(TelemetryErrorEntry.self, from: data)).map(TelemetrySnapshotEntry.init)
            case .benchmark, .usage: return nil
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
        for dir in delivering ? [sentFolder, rejectedFolder] : [folder, sentFolder, rejectedFolder] {
            trim(.event, cap: Self.eventCap, in: dir)
            trim(.error, cap: Self.errorCap, in: dir)
            trim(.benchmark, cap: Self.benchmarkCap, in: dir)
            trim(.usage, cap: Self.usageCap, in: dir)
        }
    }

    public enum Kind: String, CaseIterable, Sendable { case event, error, benchmark, usage }

    /// One file as it is stored; `body` is the file's JSON, sent as it is, and `date` its file date. A reference
    /// to a file already read (to move it) needs only `id` and `kind`.
    public struct Item: Sendable, Equatable {
        public let id: UUID
        public let kind: Kind
        public let body: Data
        public let date: Date

        public init(id: UUID, kind: Kind, body: Data = Data(), date: Date = .distantPast) {
            self.id = id
            self.kind = kind
            self.body = body
            self.date = date
        }
    }

    /// The oldest unsent files by file date, at most `limit`. A capture still in progress is held back until it
    /// finishes, or until `maintain` marks it interrupted, so the server never keeps an unfinished copy. Reads and
    /// decodes no more files than it returns.
    public func unsent(limit: Int) -> [Item] {
        let candidates = Kind.allCases.flatMap { kind in dated(kind, in: folder).map { ($0.url, $0.date, kind) } }
            .sorted { $0.1 < $1.1 }
        let decoder = JSONDecoder.iso8601
        var items: [Item] = []
        for (url, date, kind) in candidates {
            guard items.count < limit else { break }
            guard let id = UUID(uuidString: String(url.lastPathComponent.prefix(36))),
                  let body = try? Data(contentsOf: url) else { continue }
            if kind == .event, let event = try? decoder.decode(TelemetryEvent.self, from: body),
               event.outcome == .inProgress { continue }
            items.append(Item(id: id, kind: kind, body: body, date: date))
        }
        return items
    }

    /// The server has them: out of the unsent folder, kept briefly for reports and the debug view.
    public func markSent(_ items: [Item]) { move(items, to: sentFolder) }

    /// The server will never accept them: set aside so nothing loops.
    public func reject(_ items: [Item]) { move(items, to: rejectedFolder) }

    private func move(_ items: [Item], to destination: URL) {
        try? FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        for item in items {
            let target = destination.appending(path: url(item.id, item.kind).lastPathComponent)
            try? FileManager.default.removeItem(at: target)
            try? FileManager.default.moveItem(at: url(item.id, item.kind), to: target)
        }
    }

    private func url(_ id: UUID, _ kind: Kind) -> URL {
        folder.appending(path: "\(id.uuidString).\(kind.rawValue).json")
    }

    private func write(_ value: some Encodable, id: UUID, kind: Kind) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder.iso8601().encode(value).write(to: url(id, kind), options: .atomic)
    }

    private func files(_ kind: Kind, in dir: URL? = nil, keys: [URLResourceKey]? = nil) -> [URL] {
        let suffix = ".\(kind.rawValue).json"
        let all = (try? FileManager.default.contentsOfDirectory(at: dir ?? folder, includingPropertiesForKeys: keys)) ?? []
        return all.filter { $0.lastPathComponent.hasSuffix(suffix) }
    }

    private func decodeAll<T: Decodable>(_ kind: Kind, as type: T.Type) -> [T] {
        let decoder = JSONDecoder.iso8601
        // Files from an older format fail to decode and are skipped; `maintain` ages them out.
        return files(kind).compactMap { try? decoder.decode(T.self, from: Data(contentsOf: $0)) }
    }

    private func dated(_ kind: Kind, in dir: URL? = nil) -> [(url: URL, date: Date)] {
        files(kind, in: dir, keys: [.contentModificationDateKey]).map { url in
            (url, (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast)
        }
    }

    /// Deletes the oldest files of one kind (by modification date) until at most `cap` remain.
    private func trim(_ kind: Kind, cap: Int, in dir: URL) {
        let matching = dated(kind, in: dir)
        guard matching.count > cap else { return }
        for (url, _) in matching.sorted(by: { $0.date < $1.date }).prefix(matching.count - cap) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}

/// Writes telemetry off the caller's thread, in the order it was handed over, and swallows
/// failures: telemetry must never slow or break a capture.
public final class TelemetryWriter: Sendable {
    public static let app = TelemetryWriter(store: .app)
    public static let group = TelemetryWriter(store: .group)

    public let store: TelemetryStore
    /// This launch; see `TelemetryStore.maintain`.
    public let session = UUID()
    private let queue = DispatchQueue(label: "com.davidshi.literacy.telemetry", qos: .utility)
    private let finished = OSAllocatedUnfairLock<(@Sendable () -> Void)?>(initialState: nil)

    public init(store: TelemetryStore) {
        self.store = store
    }

    /// Called after a finished event or an error entry is on disk, from the writer's queue: the app uses it to
    /// start a delivery. An event still in progress doesn't call it.
    public func onFinished(_ handler: @escaping @Sendable () -> Void) {
        finished.withLock { $0 = handler }
    }

    private func notifyFinished() {
        finished.withLock { $0 }?()
    }

    public func record(_ event: TelemetryEvent) {
        queue.async { [store] in
            try? store.record(event)
            if event.outcome != .inProgress { self.notifyFinished() }
        }
    }

    public func record(_ error: TelemetryErrorEntry) {
        queue.async { [store] in
            try? store.record(error)
            self.notifyFinished()
        }
    }
    public func record(_ usage: TelemetryUsageEntry) {
        queue.async { [store] in
            try? store.record(usage)
            self.notifyFinished()
        }
    }

    public func record(_ benchmark: TelemetryBenchmark) { queue.async { [store] in try? store.record(benchmark) } }

    /// See `TelemetryStore.maintain`. Queued behind any pending writes.
    public func maintain() {
        queue.async { [store, session] in store.maintain(currentSession: session) }
    }

    /// `TelemetryStore.recent`, read after every write handed over so far is on disk, without blocking the
    /// caller: a report includes the capture that just finished and the UI thread never waits.
    public func recent(_ limit: Int) async -> [TelemetrySnapshotEntry] {
        await withCheckedContinuation { continuation in
            queue.async { [store] in continuation.resume(returning: (try? store.recent(limit)) ?? []) }
        }
    }
}
