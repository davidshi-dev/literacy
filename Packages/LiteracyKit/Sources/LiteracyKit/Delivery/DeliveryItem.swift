import Foundation

/// One request to the server: up to 100 telemetry entries as `{"entries":[{"kind","id","body"}]}`.
public struct DeliveryItem: Sendable {
    public static let maxEntries = 100

    /// Names this request; the transport writes its body under it.
    public let id: UUID
    public let entries: [TelemetryStore.Item]
    public let body: Data

    init(id: UUID = UUID(), entries: [TelemetryStore.Item], body: Data) {
        self.id = id
        self.entries = entries
        self.body = body
    }

    /// What the background session keeps with its task, so a task finishing in a later launch still says which
    /// files it carried: `kind:id` per entry.
    public var taskDescription: String {
        entries.map { "\($0.kind.rawValue):\($0.id.uuidString)" }.joined(separator: ",")
    }

    public static func entries(fromTaskDescription description: String) -> [TelemetryStore.Item] {
        description.split(separator: ",").compactMap { part in
            let pieces = part.split(separator: ":")
            guard pieces.count == 2, let kind = TelemetryStore.Kind(rawValue: String(pieces[0])),
                  let id = UUID(uuidString: String(pieces[1])) else { return nil }
            return TelemetryStore.Item(id: id, kind: kind)
        }
    }
}

/// How a send ended. `status` is nil for a network failure or no reply.
public struct DeliveryReply: Sendable {
    public let status: Int?
    /// The `error` text of a 400 or 413 reply.
    public let errorText: String?

    public init(status: Int?, errorText: String? = nil) {
        self.status = status
        self.errorText = errorText
    }
}
