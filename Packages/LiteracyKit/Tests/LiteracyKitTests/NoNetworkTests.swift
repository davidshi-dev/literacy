import Foundation
import Testing

/// 001-screenshot-translate-and-capture FR-007: a captured screenshot never leaves the device.
/// Nothing in the app, the keyboard or the kit may open a connection, so no capture path can send the image
/// and the keyboard makes no network requests (004-keyboard-translate-and-capture FR-023).
struct NoNetworkTests {
    private static let networkAPIs = ["URLSession", "URLRequest", "NWConnection", "CFSocket", "CFStream",
                                      "WKWebView", "MFMailCompose", "UIActivityViewController", "ShareLink"]

    @Test func noSourceOpensAConnectionOrSharesAnImage() throws {
        let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        var hits: [String] = []
        for folder in ["App", "Keyboard", "Share", "Packages/LiteracyKit/Sources"] {
            let root = repo.appending(path: folder)
            var scanned = 0
            let files = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
            for case let file as URL in files where file.pathExtension == "swift" {
                scanned += 1
                let source = try String(contentsOf: file, encoding: .utf8)
                hits += Self.networkAPIs.filter(source.contains).map { "\(file.lastPathComponent): \($0)" }
            }
            #expect(scanned > 0, "found sources in \(folder)")
        }
        #expect(hits.isEmpty, "\(hits)")
    }
}
