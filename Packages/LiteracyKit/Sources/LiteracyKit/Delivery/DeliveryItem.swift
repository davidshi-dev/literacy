import Foundation

/// One request to the server: up to 100 telemetry entries as `{"entries":[{"kind","id","body"}]}`, or one report as
/// `multipart/form-data`.
public struct DeliveryItem: Sendable {
    public static let maxEntries = 100

    /// What a request carries, and what a reply is filed against.
    public enum Payload: Sendable, Equatable {
        case telemetry([TelemetryStore.Item])
        case report(UUID)
    }

    /// Names this request. The transport writes its body under this name.
    public let id: UUID
    public let payload: Payload
    public let body: Data
    /// The route, for example `/v1/telemetry`.
    public let path: String
    public let contentType: String

    /// The telemetry entries this request carries (none for a report).
    public var entries: [TelemetryStore.Item] {
        if case .telemetry(let entries) = payload { entries } else { [] }
    }

    /// The report this request carries (nil for telemetry).
    public var reportID: UUID? {
        if case .report(let id) = payload { id } else { nil }
    }

    init(id: UUID = UUID(), entries: [TelemetryStore.Item], body: Data) {
        self.init(id: id, payload: .telemetry(entries), body: body, path: "/v1/telemetry", contentType: "application/json")
    }

    init(id: UUID = UUID(), report: UUID, body: Data, contentType: String) {
        self.init(id: id, payload: .report(report), body: body, path: "/v1/reports", contentType: contentType)
    }

    private init(id: UUID, payload: Payload, body: Data, path: String, contentType: String) {
        self.id = id
        self.payload = payload
        self.body = body
        self.path = path
        self.contentType = contentType
    }

    /// What the background session keeps with its task, so a task finishing in a later launch still says what it
    /// carried: `kind:id` per telemetry entry, or `report:<id>`.
    public var taskDescription: String {
        switch payload {
        case .telemetry(let entries): entries.map { "\($0.kind.rawValue):\($0.id.uuidString)" }.joined(separator: ",")
        case .report(let id): "report:\(id.uuidString)"
        }
    }

    public static func payload(fromTaskDescription description: String) -> Payload? {
        if description.hasPrefix("report:") {
            return UUID(uuidString: String(description.dropFirst("report:".count))).map(Payload.report)
        }
        let entries = entries(fromTaskDescription: description)
        return entries.isEmpty ? nil : .telemetry(entries)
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
