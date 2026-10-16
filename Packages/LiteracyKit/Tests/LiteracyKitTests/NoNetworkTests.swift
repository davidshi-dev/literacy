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
    /// The UI tests' share host (DEBUG only, `#if DEBUG` around the whole file) offers a fixture file the flow drew to the
    /// share sheet so the real extension runs; it shares no capture.
    private static let shareTestHost = "ShareTestHost.swift"

    private static let networkAPIs = ["URLSession", "URLRequest", "NWConnection", "CFSocket", "CFStream",
                                      "WKWebView", "MFMailCompose", "UIActivityViewController", "ShareLink"]

    @Test func noSourceOpensAConnectionOrSharesAnImage() throws {
        var sawShareTestHost = false
        let hits = try SourceScan.hits { name, text in
            // The system's delegate method that wakes the app for a finished background upload is not a connection.
            let source = text.replacingOccurrences(of: "handleEventsForBackgroundURLSession", with: "")
            let allowed: Set<String> = switch name {
            case Self.deliveryTransport: Self.allowedInDeliveryTransport
            case Self.shareTestHost: ["UIActivityViewController"]
            default: []
            }
            // The allowance above is safe only while the whole file is compiled out of a release build.
            var found = Self.networkAPIs.filter { !allowed.contains($0) && source.contains($0) }
            if name == Self.shareTestHost {
                sawShareTestHost = true
                if !text.hasPrefix("#if DEBUG") { found.append("must begin with #if DEBUG") }
            }
            return found
        }
        #expect(sawShareTestHost, "\(Self.shareTestHost) was scanned")
        #expect(hits.isEmpty, "\(hits)")
    }
}
