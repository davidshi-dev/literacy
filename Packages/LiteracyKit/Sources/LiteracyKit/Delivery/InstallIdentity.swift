import Foundation

/// Who sends and where (007): a random id made on first read, and the server the build was given.
/// No account, name or device identifier.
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
    /// Nil if the build has no server URL or install key (tests, fresh clone). Nothing is sent.
    public let server: Server?

    /// This process's identity. The app replaces it at launch for the UI tests' stand-in server, before anything reads it.
    nonisolated(unsafe) public static var main = InstallIdentity(defaults: AppGroup.defaults,
                                                                 info: Bundle.main.infoDictionary ?? [:])

    /// `defaults` holds the id (the app passes the App Group's, so extensions share it).
    /// `info` is the bundle's info dictionary with `LiteracyAPIURL` and `LiteracyInstallKey`.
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
