import Foundation

/// Who is sending and where to (007-telemetry-logging): a random id created on first read, and the server the build
/// was given. No account, name or device identifier.
public struct InstallIdentity: Sendable {
    public struct Server: Sendable, Equatable {
        public let url: URL
        public let key: String

        public init(url: URL, key: String) {
            self.url = url
            self.key = key
        }
    }

    public let id: UUID
    /// Nil when the build has no server URL or install key (tests, a fresh clone): nothing is sent.
    public let server: Server?

    /// `defaults` holds the id (the app passes the App Group's, so the extensions see the same one); `info` is the
    /// bundle's info dictionary, which carries `LiteracyAPIURL` and `LiteracyInstallKey` from the build settings.
    public init(defaults: UserDefaults, info: [String: Any]) {
        let key = "installID"
        if let stored = defaults.string(forKey: key).flatMap(UUID.init(uuidString:)) {
            id = stored
        } else {
            id = UUID()
            defaults.set(id.uuidString, forKey: key)
        }
        if let url = (info["LiteracyAPIURL"] as? String).flatMap({ URL(string: $0) }), url.scheme != nil, url.host() != nil,
           let installKey = info["LiteracyInstallKey"] as? String, !installKey.isEmpty {
            server = Server(url: url, key: installKey)
        } else {
            server = nil
        }
    }
}
