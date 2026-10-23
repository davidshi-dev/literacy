import Foundation

/// How the kit's JSON files (feedback reports, telemetry) are written and read: ISO 8601 dates, sorted keys.
extension JSONEncoder {
    /// `pretty` for files a person reads (feedback reports).
    static func iso8601(pretty: Bool = false) -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        return e
    }
}

extension JSONDecoder {
    static var iso8601: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
