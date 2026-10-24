import Foundation
import LiteracyKit
import UniformTypeIdentifiers

/// Reads what the share sheet hands over into `SharedPayload`s, only as many pictures as are shown
/// (`ShareIntake.pictureLimit`). Files are memory-mapped, not copied, so their bytes stay out of the
/// extension's memory until a page is decoded. Nothing is copied into a container.
/// Runs off the main actor, one item at a time; an item that never answers is declined as too slow.
enum PayloadLoader {
    /// The Safari preprocessing script's result key (`Share/PageText.js`).
    private static let propertyList = UTType.propertyList.identifier

    /// The share sheet's providers, handed to the loader once and not touched by anything else meanwhile.
    struct Providers: @unchecked Sendable {
        let list: [NSItemProvider]
        init(_ items: [NSExtensionItem]) { list = items.flatMap { $0.attachments ?? [] } }
    }

    /// Each item has `ShareIntake.Timeouts` to answer, by kind; `progress` sees what is loaded after every item.
    static func load(_ shared: Providers, progress: @MainActor @Sendable ([SharedPayload]) -> Void) async -> [SharedPayload] {
        await ShareIntake.load(count: shared.list.count, kind: { kind(of: shared.list[$0]) }, progress: progress) { index, picturesLeft in
            await payload(for: shared.list[index], picturesLeft: picturesLeft)
        }
    }

    private static func kind(of provider: NSItemProvider) -> ShareIntake.Kind {
        provider.hasItemConformingToTypeIdentifier(UTType.pdf.identifier)
            || provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) ? .picture : .text
    }

    private static func payload(for provider: NSItemProvider, picturesLeft: Int) async -> SharedPayload {
        if provider.hasItemConformingToTypeIdentifier(propertyList), let page = await pageText(provider) {
            return page
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.pdf.identifier),
           let data = await file(provider, UTType.pdf.identifier) {
            // A PDF past the limit is opened for its page count only.
            return picturesLeft > 0 ? .pdf(data) : .skipped(PDFPages(data: data)?.count ?? 0)
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            if picturesLeft == 0 { return .skipped(1) }
            if let data = await file(provider, UTType.image.identifier) { return .image(data) }
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
           let url = await item(provider, UTType.url.identifier, as: URL.self) {
            // A file URL is the system's temporary copy of a shared file: read it, never keep it.
            if url.isFileURL { return filePayload(url, picturesLeft: picturesLeft) }
            return .link(url, pageText: nil)
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
           let text = await item(provider, UTType.plainText.identifier, as: String.self) {
            return .text(text)
        }
        return .unsupported
    }

    private static func filePayload(_ url: URL, picturesLeft: Int) -> SharedPayload {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return .unsupported }
        let isPicture = type.conforms(to: .pdf) || type.conforms(to: .image)
        if isPicture, picturesLeft == 0 {
            // Counted without decoding: a PDF is opened for its page count only.
            guard type.conforms(to: .pdf) else { return .skipped(1) }
            return .skipped(mapped(url).flatMap { PDFPages(data: $0)?.count } ?? 0)
        }
        guard let data = mapped(url) else { return .unsupported }
        if type.conforms(to: .pdf) { return .pdf(data) }
        if type.conforms(to: .image) { return .image(data) }
        if type.conforms(to: .plainText), let text = String(data: data, encoding: .utf8) { return .text(text) }
        return .unsupported
    }

    private static func mapped(_ url: URL) -> Data? { try? Data(contentsOf: url, options: .alwaysMapped) }

    /// Safari's preprocessing result: the page address and its visible text.
    private static func pageText(_ provider: NSItemProvider) async -> SharedPayload? {
        let values: [String: String]? = await callback { done in
            provider.loadItem(forTypeIdentifier: propertyList) { item, _ in
                let results = (item as? [String: Any])?[NSExtensionJavaScriptPreprocessingResultsKey] as? [String: Any]
                done(results?.compactMapValues { $0 as? String })
            }
        }
        guard let values, let address = values["url"].flatMap(URL.init(string:)) else { return nil }
        return .link(address, pageText: values["text"])
    }

    /// The one wrapper that turns a share-sheet callback into an async value.
    private static func callback<T: Sendable>(_ start: (@escaping @Sendable (T?) -> Void) -> Void) async -> T? {
        await withCheckedContinuation { continuation in start { continuation.resume(returning: $0) } }
    }

    private static func item<T: Sendable>(_ provider: NSItemProvider, _ type: String, as _: T.Type) async -> T? {
        await callback { done in provider.loadItem(forTypeIdentifier: type) { item, _ in done(item as? T) } }
    }

    /// The shared file, memory-mapped inside the system's temporary copy (which is removed after the callback).
    private static func file(_ provider: NSItemProvider, _ type: String) async -> Data? {
        await callback { done in
            _ = provider.loadFileRepresentation(forTypeIdentifier: type) { url, _ in done(url.flatMap(mapped)) }
        }
    }
}
