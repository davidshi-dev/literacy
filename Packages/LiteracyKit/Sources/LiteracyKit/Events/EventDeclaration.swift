import Foundation

/// One named event and the fields it may carry (007-telemetry-logging, Story 6). Declared once; `EventRecorder`
/// drops any event that does not match. There is no free-text field type: a field is a number, a flag, a choice
/// from a declared list, or an id (a language or entry id, at most `maxIDLength` characters).
public struct EventDeclaration: Sendable {
    public enum Field: Sendable, Equatable {
        case number, flag, choice([String]), id
    }

    public static let maxIDLength = 64

    public let name: String
    public let fields: [String: Field]

    public init(_ name: String, fields: [String: Field] = [:]) {
        self.name = name
        self.fields = fields
    }

    /// The name of the first field that does not match, as `name.field`; nil when every value fits.
    func firstMismatch(_ values: [String: EventValue]) -> String? {
        for (key, value) in values.sorted(by: { $0.key < $1.key }) {
            guard let field = fields[key], value.fits(field) else { return "\(name).\(key)" }
        }
        return nil
    }
}
