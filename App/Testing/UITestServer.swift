#if DEBUG
import Foundation
import LiteracyKit

/// The server stand-in for UI tests (`-uitest-server recording | offline`, 007-telemetry-logging): the simulator can't
/// drop the network and the Worker isn't reachable from it, so a transport behind the same protocol takes the
/// request instead.
///
/// - `recording` writes each request to `Documents/UITestServer/<id>.json` (install id, app version, key and the
///   request body) and replies 200.
/// - `offline` holds every request and never replies, as a phone with no connection does; a relaunch with
///   `recording` then sends what was held.
final class UITestServerTransport: DeliveryTransport, @unchecked Sendable {
    enum Mode: String { case recording, offline }

    private let mode: Mode
    private let folder: URL
    private let onReply: @Sendable (DeliveryItem.Payload, DeliveryReply) -> Void
    private let lock = NSLock()
    private var held: Set<UUID> = []

    init(mode: Mode, folder: URL = URL.documentsDirectory.appending(path: "UITestServer"),
         onReply: @escaping @Sendable (DeliveryItem.Payload, DeliveryReply) -> Void) {
        self.mode = mode
        self.folder = folder
        self.onReply = onReply
    }

    func send(_ item: DeliveryItem, to server: InstallIdentity.Server, installID: UUID, appVersion: String) {
        switch mode {
        case .offline:
            lock.withLock {
                held.formUnion(item.entries.map(\.id))
                if let report = item.reportID { held.insert(report) }
            }
        case .recording:
            // Telemetry is JSON; a report is multipart, recorded as its part names and the report's own JSON.
            var body: Any = (try? JSONSerialization.jsonObject(with: item.body)) ?? [:]
            if let report = item.reportID {
                let text = String(decoding: item.body, as: UTF8.self)
                let names = text.components(separatedBy: "form-data; name=\"").dropFirst()
                    .compactMap { $0.split(separator: "\"").first }.map(String.init)
                body = ["report": report.uuidString, "path": item.path, "parts": names]
            }
            let request: [String: Any] = ["installID": installID.uuidString, "appVersion": appVersion,
                                          "key": server.key, "body": body]
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if let data = try? JSONSerialization.data(withJSONObject: request, options: [.sortedKeys]),
               (try? data.write(to: folder.appending(path: "\(item.id.uuidString).json"), options: .atomic)) != nil {
                onReply(item.payload, DeliveryReply(status: 200))
            }
        }
    }

    func inFlight() async -> Set<UUID> { lock.withLock { held } }

    func cancel(report: UUID) async { lock.withLock { _ = held.remove(report) } }
}

extension UITestProfile {
    /// The stand-in server's identity: the build has no server URL or key on the simulator, so the queue would send
    /// nothing. Nil in a normal run.
    static var serverIdentity: InstallIdentity? {
        guard serverMode != nil else { return nil }
        return InstallIdentity(defaults: AppGroup.defaults,
                               info: ["LiteracyAPIURL": "https://uitest.invalid", "LiteracyInstallKey": "uitest-key"])
    }

    /// A counter store cleared at each launch, so earlier runs' sends never fill the day's cap. Nil in a normal run.
    static var deliveryDefaults: UserDefaults? {
        guard serverMode != nil, let defaults = UserDefaults(suiteName: "uitest-delivery") else { return nil }
        defaults.removePersistentDomain(forName: "uitest-delivery")
        return defaults
    }

    private static var serverMode: UITestServerTransport.Mode? {
        UserDefaults.standard.string(forKey: "uitest-server").flatMap(UITestServerTransport.Mode.init(rawValue:))
    }

    static func serverTransport(
        onReply: @escaping @Sendable (DeliveryItem.Payload, DeliveryReply) -> Void
    ) -> DeliveryTransport? {
        serverMode.map { UITestServerTransport(mode: $0, onReply: onReply) }
    }
}
#endif
