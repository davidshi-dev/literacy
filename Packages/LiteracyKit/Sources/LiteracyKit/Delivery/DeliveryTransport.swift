import Foundation

/// Sends one request and reports the reply later through `DeliveryQueue.complete`; the real one is a background
/// session, so the reply may arrive in a later launch.
public protocol DeliveryTransport: Sendable {
    func send(_ item: DeliveryItem, to server: InstallIdentity.Server, installID: UUID, appVersion: String)
    /// The ids of the entries whose requests are still in flight.
    func inFlight() async -> Set<UUID>
}
