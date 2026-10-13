import Foundation
@testable import LiteracyKit

/// A `DeliveryTransport` that keeps what it was asked to send; a test calls `DeliveryQueue.complete` itself, as the
/// background session's delegate would.
final class FakeTransport: DeliveryTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var _sent: [DeliveryItem] = []
    private var _inFlight: Set<UUID> = []

    var sent: [DeliveryItem] { lock.withLock { _sent } }

    func holdInFlight(_ ids: Set<UUID>) { lock.withLock { _inFlight = ids } }

    func send(_ item: DeliveryItem, to server: InstallIdentity.Server, installID: UUID, appVersion: String) {
        lock.withLock { _sent.append(item) }
    }

    func inFlight() async -> Set<UUID> { lock.withLock { _inFlight } }
}
