import Foundation

/// Sends one request. The reply reaches `DeliveryQueue.complete` later. The real transport is a background session,
/// so the reply can arrive in a later launch.
public protocol DeliveryTransport: Sendable {
    func send(_ item: DeliveryItem, to server: InstallIdentity.Server, installID: UUID, appVersion: String)
    /// The ids of the telemetry entries and reports whose requests are still in flight.
    func inFlight() async -> Set<UUID>
    /// Stops the upload in flight for a report that was edited or deleted.
    func cancel(report: UUID) async
}
