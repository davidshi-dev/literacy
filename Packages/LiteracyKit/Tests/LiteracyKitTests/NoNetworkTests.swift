import Foundation
import Testing

/// A captured screenshot never leaves the device.
/// Nothing in the app, the keyboard or the kit may open a connection, so no capture path can send the image
/// and the keyboard makes no network requests. The one exception is the delivery transport, which sends telemetry
/// (and, with 006-error-and-feature-reports, filed reports) to the owner's server (constitution principle I): the only
/// file allowed `URLSession` and `URLRequest`.
struct NoNetworkTests {
    private static let deliveryTransport = "BackgroundTransport.swift"
    private static let allowedInDeliveryTransport: Set<String> = ["URLSession", "URLRequest"]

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
                // The system's delegate method that wakes the app for a finished background upload is not a connection.
                let source = try String(contentsOf: file, encoding: .utf8)
                    .replacingOccurrences(of: "handleEventsForBackgroundURLSession", with: "")
                let allowed = file.lastPathComponent == Self.deliveryTransport ? Self.allowedInDeliveryTransport : []
                hits += Self.networkAPIs.filter { !allowed.contains($0) && source.contains($0) }
                    .map { "\(file.lastPathComponent): \($0)" }
            }
            #expect(scanned > 0, "found sources in \(folder)")
        }
        #expect(hits.isEmpty, "\(hits)")
    }
}
