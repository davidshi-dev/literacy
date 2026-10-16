import Foundation

/// Hands unsent telemetry to a transport and files each reply (007-telemetry-logging Story 4). It keeps no list of
/// its own: what is unsent is what sits in the stores' top-level folders. It sends no more than `dailyCap` entries
/// per UTC day, and a 429 holds telemetry until the next UTC day so a triggered flush doesn't ask again.
/// `UserDefaults` is thread-safe but not `Sendable`; the counter's read-modify-write is under `lock`.
public final class DeliveryQueue: @unchecked Sendable {
    public static let dailyCap = 1_000

    private let stores: [TelemetryStore]
    private let feedback: FeedbackStore?
    private let server: InstallIdentity.Server?
    private let installID: UUID
    private let appVersion: String
    private let transport: DeliveryTransport
    private let defaults: UserDefaults
    private let now: @Sendable () -> Date
    private let lock = NSLock()

    /// `stores` are the app's and the group's; the first also receives the error entry for a rejected request.
    /// `feedback` is where waiting reports are; without it only telemetry is sent.
    public init(stores: [TelemetryStore], feedback: FeedbackStore? = nil, server: InstallIdentity.Server?,
                installID: UUID, appVersion: String, transport: DeliveryTransport, defaults: UserDefaults,
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.stores = stores
        self.feedback = feedback
        self.server = server
        self.installID = installID
        self.appVersion = appVersion
        self.transport = transport
        self.defaults = defaults
        self.now = now
    }

    /// Everything that can go now: telemetry first, then waiting reports oldest first.
    public func pending() async -> [DeliveryItem] {
        guard server != nil else { return [] }
        let flying = await transport.inFlight()
        return await telemetryRequests(flying: flying) + reportRequests(flying: flying)
    }

    /// Unsent, finished entries not already in flight, oldest first, in requests of at most 100, within what is left
    /// of today's cap.
    private func telemetryRequests(flying: Set<UUID>) async -> [DeliveryItem] {
        let day = currentDay()
        let (sentToday, heldDay) = lock.withLock { (count(on: day), defaults.object(forKey: Keys.holdDay) as? Int) }
        guard heldDay != day else { return [] }
        let budget = Self.dailyCap - sentToday - flying.count
        guard budget > 0 else { return [] }

        var candidates: [(item: TelemetryStore.Item, store: TelemetryStore)] = []
        for store in stores {
            candidates += store.unsent(limit: budget + flying.count).map { ($0, store) }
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

    /// Waiting reports not already in flight, one multipart request each. Held until tomorrow after a 429.
    private func reportRequests(flying: Set<UUID>) -> [DeliveryItem] {
        guard let feedback, lock.withLock({ defaults.object(forKey: Keys.reportHoldDay) as? Int }) != currentDay(),
              let waiting = try? feedback.unsent() else { return [] }
        return waiting.filter { !flying.contains($0.id) }.compactMap { report in
            guard let json = try? JSONEncoder.feedback.encode(report.limited()) else { return nil }
            var form = Multipart()
            form.add(name: "report", contentType: "application/json", data: json)
            if report.hasAttachment, let image = feedback.attachment(for: report) {
                form.add(name: "original", contentType: "image/png", data: image, filename: "original.png")
            }
            if report.hasTranslatedView, let image = feedback.translatedView(for: report) {
                form.add(name: "translated", contentType: "image/png", data: image, filename: "translated.png")
            }
            return DeliveryItem(report: report.id, body: form.finished, contentType: form.contentType)
        }
    }

    /// Stops the upload in flight for `report`, so an edited report goes again with its new content.
    public func requeue(_ report: UUID) async {
        await transport.cancel(report: report)
    }

    /// Files a reply against telemetry entries (see `complete(_:reply:)` for a payload).
    public func complete(_ entries: [TelemetryStore.Item], reply: DeliveryReply) {
        complete(.telemetry(entries), reply: reply)
    }

    /// Files a reply. Telemetry: 200 moves the entries to `Sent/` and counts them against today; 400 or 413 sets them
    /// aside and records one error entry; 429 holds telemetry until tomorrow. A report: 200 marks it sent; 400 or
    /// 413 marks it failed with the server's reason (and records one error entry); 429 holds reports until
    /// tomorrow. Anything else leaves it to be sent again.
    public func complete(_ payload: DeliveryItem.Payload, reply: DeliveryReply) {
        switch payload {
        case .telemetry(let entries): completeTelemetry(entries, reply: reply)
        case .report(let id): completeReport(id, reply: reply)
        }
    }

    private func completeReport(_ id: UUID, reply: DeliveryReply) {
        switch reply.status {
        case 200:
            try? feedback?.markSent([id])
        case 400, 413:
            let reason = reply.errorText ?? "the server refused the report (\(reply.status ?? 0))"
            try? feedback?.markFailed(id, reason: reason)
            try? stores.first?.record(TelemetryErrorEntry(stage: "delivery", error: DeliveryRejected(status: reply.status ?? 0, reason: reason),
                                                          languagePairID: "", appVersion: appVersion))
        case 429:
            lock.withLock { defaults.set(currentDay(), forKey: Keys.reportHoldDay) }
        default:
            break
        }
    }

    private func completeTelemetry(_ entries: [TelemetryStore.Item], reply: DeliveryReply) {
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
        static let reportHoldDay = "delivery.reportHoldDay"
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
    var description: String { "server refused a request (\(status)): \(reason)" }
}
