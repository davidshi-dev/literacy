import Foundation

/// The full licence texts the app ships (`tools/build_licences.py`): the input engine's notices and licences, and the
/// MIT licences of jieba and the HSK list. Shown on About's Licences screen.
public enum LicenceTexts {
    /// The text as paragraphs (blank-line separated), so a screen builds them lazily.
    public static func paragraphs() -> [String] {
        guard let url = Bundle.module.url(forResource: "licences", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.components(separatedBy: "\n\n").filter { !$0.isEmpty }
    }
}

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
