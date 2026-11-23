import Foundation

/// Hands unsent telemetry to a transport and files each reply (007 Story 4). It keeps no list:
/// unsent entries are the files in the stores' top-level folders. It sends at most `dailyCap` entries per UTC day.
/// A 429 holds telemetry until the next UTC day. `UserDefaults` is thread-safe but not `Sendable`,
/// so `lock` guards the counter's read-modify-write.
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
    private let log: DiagnosticsLog
    private let lock = NSLock()

    /// `stores` are the app's and the group's; the first also receives the error entry for a rejected request.
    /// `feedback` is where waiting reports are; without it only telemetry is sent.
    public init(stores: [TelemetryStore], feedback: FeedbackStore? = nil, server: InstallIdentity.Server?,
                installID: UUID, appVersion: String, transport: DeliveryTransport, defaults: UserDefaults,
                now: @escaping @Sendable () -> Date = { Date() }, log: DiagnosticsLog = .app) {
        self.log = log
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

    /// Unsent, finished entries not in flight, oldest first, in requests of at most 100, within today's remaining cap.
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
            // A file that is not JSON is never accepted. Set it aside.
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
            guard let json = try? JSONEncoder.iso8601(pretty: true).encode(report.limited()) else { return nil }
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

    /// Files a reply. Telemetry: 200 moves entries to `Sent/` and counts them against today.
    /// 400 or 413 sets them aside and records one error entry. 429 holds telemetry until tomorrow.
    /// Report: 200 marks it sent. 400 or 413 marks it failed with the server's reason and records one error entry.
    /// 429 holds reports until tomorrow. Any other status leaves it to send again.
    public func complete(_ payload: DeliveryItem.Payload, reply: DeliveryReply) {
        switch payload {
        case .telemetry(let entries): completeTelemetry(entries, reply: reply)
        case .report(let id): completeReport(id, reply: reply)
        }
    }

    private func completeReport(_ id: UUID, reply: DeliveryReply) {
        if reply.status == 200 {
            try? feedback?.markSent([id])
        } else {
            fail(reply, route: "report", holdKey: Keys.reportHoldDay) {
                try? feedback?.markFailed(id, reason: reply.errorText ?? "the server refused the report (\(reply.status ?? 0))")
            }
        }
    }

    private func completeTelemetry(_ entries: [TelemetryStore.Item], reply: DeliveryReply) {
        if reply.status == 200 {
            for store in stores { store.markSent(entries) }
            lock.withLock {
                let day = currentDay()
                defaults.set(day, forKey: Keys.day)
                defaults.set(count(on: day) + entries.count, forKey: Keys.count)
            }
        } else {
            fail(reply, route: "telemetry", holdKey: Keys.holdDay) { for store in stores { store.reject(entries) } }
        }
    }

    /// A reply that is not 200. 400 and 413 run `refuse` and record one error entry naming the route and the server's reason
/// (every server reason is a fixed string or names a server-side field, never client content).
    /// 429 holds that kind until tomorrow. Any other status changes nothing, so the item is sent again.
    private func fail(_ reply: DeliveryReply, route: String, holdKey: String, refuse: () -> Void) {
        // Route and server reason only: never the body, so a 400 seen on the server can be matched on the phone.
        if let status = reply.status { log.write("delivery \(route) failed \(status): \(reply.errorText ?? "no reason")") }
        switch reply.status {
        case 400, 413:
            refuse()
            try? stores.first?.record(TelemetryErrorEntry(
                stage: "delivery", message: "DeliveryRejected \(reply.status ?? 0) \(route): \(reply.errorText ?? "no reason")",
                languagePairID: "", appVersion: appVersion))
        case 429:
            lock.withLock { defaults.set(currentDay(), forKey: holdKey) }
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
