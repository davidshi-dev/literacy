import Foundation

/// A licence notice a bundled dataset or library requires the app to show (`docs/LICENSES.md`).
public struct LicenceCredit: Equatable, Sendable {
    public struct Link: Equatable, Sendable {
        public let title: String
        public let url: URL
        public init(_ title: String, _ url: String) { self.title = title; self.url = URL(string: url)! }
    }

    /// The About section's title.
    public let title: String
    public let notice: String
    public let links: [Link]

    public init(title: String, notice: String, links: [Link]) {
        self.title = title; self.notice = notice; self.links = links
    }
}
