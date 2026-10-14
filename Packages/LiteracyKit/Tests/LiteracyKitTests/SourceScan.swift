import Foundation
import Testing

/// The one walk over the app, keyboard, share extension and kit sources that the static-scan tests share.
enum SourceScan {
    static let folders = ["App", "Keyboard", "Share", "Packages/LiteracyKit/Sources"]

    /// Runs `check` on every Swift source (file name and text) and returns what it reports.
    /// Fails the calling test if a folder holds no sources, so the scan can't pass by finding nothing.
    static func hits(filePath: String = #filePath, check: (_ fileName: String, _ source: String) -> [String]) throws -> [String] {
        let repo = URL(filePath: filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        var hits: [String] = []
        for folder in folders {
            var scanned = 0
            let files = try #require(FileManager.default.enumerator(at: repo.appending(path: folder),
                                                                    includingPropertiesForKeys: nil))
            for case let file as URL in files where file.pathExtension == "swift" {
                scanned += 1
                let name = file.lastPathComponent
                hits += check(name, try String(contentsOf: file, encoding: .utf8)).map { "\(name): \($0)" }
            }
            #expect(scanned > 0, "found sources in \(folder)")
        }
        return hits
    }
}
