import Foundation

/// Hands unsent telemetry to a transport and files each reply (007-telemetry-logging Story 4). It keeps no list of
/// its own: what is unsent is what sits in the stores' top-level folders. It sends no more than `dailyCap` entries
/// per UTC day, and a 429 holds telemetry until the next UTC day so a triggered flush doesn't ask again.
/// `UserDefaults` is thread-safe but not `Sendable`; the counter's read-modify-write is under `lock`.
public final class DeliveryQueue: @unchecked Sendable {
    public static let dailyCap = 1_000

    private let stores: [TelemetryStore]
    private let server: InstallIdentity.Server?
    private let installID: UUID
    private let appVersion: String
    private let session: UUID
    private let transport: DeliveryTransport
    private let defaults: UserDefaults
    private let now: @Sendable () -> Date
    private let lock = NSLock()

    /// `stores` are the app's and the group's; the first also receives the error entry for a rejected batch.
    public init(stores: [TelemetryStore], server: InstallIdentity.Server?, installID: UUID, appVersion: String,
                session: UUID, transport: DeliveryTransport, defaults: UserDefaults,
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.stores = stores
        self.server = server
        self.installID = installID
        self.appVersion = appVersion
        self.session = session
        self.transport = transport
        self.defaults = defaults
        self.now = now
    }

    /// Everything that can go now: unsent, finished entries not already in flight, oldest first, in requests of at
    /// most 100, within what is left of today's cap.
    public func pending() async -> [DeliveryItem] {
        guard server != nil else { return [] }
        let day = currentDay()
        let (sentToday, heldDay) = lock.withLock { (count(on: day), defaults.object(forKey: Keys.holdDay) as? Int) }
        guard heldDay != day else { return [] }
        let flying = await transport.inFlight()
        let budget = Self.dailyCap - sentToday - flying.count
        guard budget > 0 else { return [] }

        var candidates: [(item: TelemetryStore.Item, store: TelemetryStore)] = []
        for store in stores {
            candidates += store.unsent(currentSession: session, limit: budget + flying.count).map { ($0, store) }
        }
        let chosen = candidates.sorted { $0.item.date < $1.item.date }.filter { !flying.contains($0.item.id) }.prefix(budget)

        var entries: [[String: Any]] = []
        var items: [TelemetryStore.Item] = []
        var batches: [DeliveryItem] = []
        func closeBatch() {
            guard !items.isEmpty,
                  let body = try? JSONSerialization.data(withJSONObject: ["entries": entries], options: [.sortedKeys]) else { return }
            batches.append(DeliveryItem(entries: items, body: body))
            entries = []
            items = []
        }
        for (item, store) in chosen {
            // A file that isn't JSON can never be accepted: set it aside rather than keep it forever.
            guard let object = try? JSONSerialization.jsonObject(with: item.body) as? [String: Any] else {
                store.reject([item])
                continue
            }
            entries.append(["kind": item.kind.rawValue, "id": item.id.uuidString, "body": object])
            items.append(item)
            if items.count == DeliveryItem.maxEntries { closeBatch() }
        }
        closeBatch()
        return batches
    }

    /// Hands every pending request to the transport.
    public func flush() async {
        guard let server else { return }
        for item in await pending() {
            transport.send(item, to: server, installID: installID, appVersion: appVersion)
        }
    }

    /// Files a reply: 200 moves the entries to `Sent/` and counts them against today; 400 or 413 sets them aside
    /// and records one error entry; 429 holds telemetry until tomorrow; anything else leaves them to be sent again.
    public func complete(_ entries: [TelemetryStore.Item], reply: DeliveryReply) {
        switch reply.status {
        case 200:
            for store in stores { store.markSent(entries) }
            lock.withLock {
                let day = currentDay()
                defaults.set(day, forKey: Keys.day)
                defaults.set(count(on: day) + entries.count, forKey: Keys.count)
            }
        case 400, 413:
            for store in stores { store.reject(entries) }
            let error = DeliveryRejected(status: reply.status ?? 0, reason: reply.errorText ?? "no reason given")
            try? stores.first?.record(TelemetryErrorEntry(stage: "delivery", error: error, languagePairID: "", appVersion: appVersion))
        case 429:
            lock.withLock { defaults.set(currentDay(), forKey: Keys.holdDay) }
        default:
            break
        }
    }

    private enum Keys {
        static let day = "delivery.day"
        static let count = "delivery.count"
        static let holdDay = "delivery.holdDay"
    }

    /// UTC days since the epoch, so the cap resets at 00:00 UTC.
    private func currentDay() -> Int { Int(now().timeIntervalSince1970 / 86_400) }

    private func count(on day: Int) -> Int {
        defaults.object(forKey: Keys.day) as? Int == day ? defaults.integer(forKey: Keys.count) : 0
    }
}

struct DeliveryRejected: Error, CustomStringConvertible {
    let status: Int
    let reason: String
    var description: String { "server refused a batch (\(status)): \(reason)" }
}
