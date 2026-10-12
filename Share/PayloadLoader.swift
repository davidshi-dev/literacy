import Foundation
import LiteracyKit
import UniformTypeIdentifiers

/// Reads what the share sheet hands over into `SharedPayload`s (002-viewing-capture FR-006, FR-016–FR-018).
/// Everything is read into memory; nothing is copied into a container (FR-010).
@MainActor
enum PayloadLoader {
    /// The Safari preprocessing script's result key (`Share/PageText.js`).
    private static let propertyList = UTType.propertyList.identifier

    static func load(_ items: [NSExtensionItem]) async -> [SharedPayload] {
        var payloads: [SharedPayload] = []
        for provider in items.flatMap({ $0.attachments ?? [] }) {
            payloads.append(await payload(for: provider))
        }
        return payloads
    }

    private static func payload(for provider: NSItemProvider) async -> SharedPayload {
        if provider.hasItemConformingToTypeIdentifier(propertyList), let page = await pageText(provider) {
            return page
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.pdf.identifier),
           let data = await data(provider, UTType.pdf.identifier) {
            return .pdf(data)
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier),
           let data = await data(provider, UTType.image.identifier) {
            return .image(data)
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
           let url = await url(provider) {
            // A file URL is the system's temporary copy of a shared file: read it, never keep it.
            if url.isFileURL, let data = try? Data(contentsOf: url) { return filePayload(data, url: url) }
            return .link(url, pageText: nil)
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
           let text = await string(provider) {
            return .text(text)
        }
        return .unsupported
    }

    private static func filePayload(_ data: Data, url: URL) -> SharedPayload {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return .unsupported }
        if type.conforms(to: .pdf) { return .pdf(data) }
        if type.conforms(to: .image) { return .image(data) }
        if type.conforms(to: .plainText), let text = String(data: data, encoding: .utf8) { return .text(text) }
        return .unsupported
    }

    /// Safari's preprocessing result: the page address and its visible text.
    private static func pageText(_ provider: NSItemProvider) async -> SharedPayload? {
        let values: [String: String]? = await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: propertyList) { item, _ in
                let results = (item as? [String: Any])?[NSExtensionJavaScriptPreprocessingResultsKey] as? [String: Any]
                continuation.resume(returning: results?.compactMapValues { $0 as? String })
            }
        }
        guard let values, let address = values["url"].flatMap(URL.init(string:)) else { return nil }
        return .link(address, pageText: values["text"])
    }

    private static func data(_ provider: NSItemProvider, _ type: String) async -> Data? {
        await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: type) { data, _ in continuation.resume(returning: data) }
        }
    }

    private static func url(_ provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.url.identifier) { item, _ in
                continuation.resume(returning: item as? URL)
            }
        }
    }

    private static func string(_ provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) { item, _ in
                continuation.resume(returning: item as? String)
            }
        }
    }
}
