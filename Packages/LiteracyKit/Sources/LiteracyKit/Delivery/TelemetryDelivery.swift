import Foundation

/// The app's one delivery: an identity, a queue and a transport wired together, with flushes coalesced
/// (007-telemetry-logging). Launch, foreground and each finished capture all call `flush()`; overlapping calls become
/// one more pass, so the same entries are never handed to the transport twice before it lists them as in flight.
public final class TelemetryDelivery: @unchecked Sendable {
    public let transport: DeliveryTransport
    private let queue: DeliveryQueue
    private let lock = NSLock()
    private var running = false
    private var again = false

    /// `makeTransport` receives the reply handler to give the transport, which routes every reply to the queue.
    public init(stores: [TelemetryStore], feedback: FeedbackStore? = nil, server: InstallIdentity.Server?,
                installID: UUID, appVersion: String, defaults: UserDefaults,
                makeTransport: (@escaping @Sendable (DeliveryItem.Payload, DeliveryReply) -> Void) -> DeliveryTransport) {
        let holder = QueueHolder()
        let transport = makeTransport { [holder] payload, reply in holder.queue?.complete(payload, reply: reply) }
        let queue = DeliveryQueue(stores: stores, feedback: feedback, server: server, installID: installID, appVersion: appVersion,
                                  transport: transport, defaults: defaults)
        holder.queue = queue
        self.transport = transport
        self.queue = queue
    }

    /// Sends everything pending. If a flush is already running it asks that one to go round once more and returns.
    public func flush() async {
        let mine = lock.withLock { () -> Bool in
            if running { again = true; return false }
            running = true
            return true
        }
        guard mine else { return }
        while true {
            await queue.flush()
            let more = lock.withLock { () -> Bool in
                if again { again = false; return true }
                running = false
                return false
            }
            if !more { return }
        }
    }

    /// Stops the upload in flight for an edited or deleted report.
    public func requeue(_ report: UUID) async {
        await queue.requeue(report)
    }

    private final class QueueHolder: @unchecked Sendable {
        weak var queue: DeliveryQueue?
    }
}
