import CryptoKit
import Foundation

/// The string under which the kit keeps the day of a gated app. It comes from the encoded token,
/// which is opaque. If a token encodes differently (iOS can expire a token), the key changes.
/// The app then starts again as a new app with a count of 5.
enum GateAppKey {
    static func key(forEncoded data: Data) -> String {
        SHA256.hash(data: data).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    /// Nil if the token cannot be encoded.
    static func key(for token: some Encodable) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(token)).map(key(forEncoded:))
    }
}
