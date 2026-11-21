import Foundation

/// The link a word widget carries (017-daily-word): the app opens the word's entry from it.
public struct WordLink: Equatable, Sendable {
    public static let scheme = "literacy"
    private static let host = "word"

    public let language: String
    public let native: String
    public let text: String

    public init(language: String, native: String, text: String) {
        self.language = language
        self.native = native
        self.text = text
    }

    public var url: URL {
        var parts = URLComponents()
        parts.scheme = Self.scheme
        parts.host = Self.host
        parts.queryItems = [URLQueryItem(name: "language", value: language), URLQueryItem(name: "native", value: native),
                            URLQueryItem(name: "text", value: text)]
        return parts.url ?? URL(fileURLWithPath: "/")
    }

    /// Nil for a link of another scheme or host, or one with a missing part.
    public init?(url: URL) {
        guard url.scheme == Self.scheme, url.host == Self.host,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value.flatMap { $0.isEmpty ? nil : $0 } }
        guard let language = value("language"), let native = value("native"), let text = value("text") else { return nil }
        self.init(language: language, native: native, text: text)
    }
}
