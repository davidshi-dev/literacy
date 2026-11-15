import Foundation

/// A value an event carries. Stored as a plain JSON number, boolean or string.
public enum EventValue: Codable, Sendable, Equatable {
    case number(Double)
    case flag(Bool)
    case choice(String)
    case id(String)

    func fits(_ field: EventDeclaration.Field) -> Bool {
        switch (self, field) {
        case (.number, .number), (.flag, .flag): true
        case let (.choice(value), .choice(allowed)): allowed.contains(value)
        case let (.id(value), .id): value.count <= EventDeclaration.maxIDLength
        default: false
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .number(let value): try container.encode(value)
        case .flag(let value): try container.encode(value)
        case .choice(let value), .id(let value): try container.encode(value)
        }
    }

    /// A stored string is read back as `.choice`: the declaration, not the file, says whether it was a choice or an id.
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Bool.self) { self = .flag(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else { self = .choice(try container.decode(String.self)) }
    }
}

/// One recorded event as stored: the declared values plus what the recorder adds.
public struct TelemetryUsageEntry: Codable, Identifiable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public let name: String
    public let installID: UUID
    public let appVersion: String
    public let values: [String: EventValue]
}
