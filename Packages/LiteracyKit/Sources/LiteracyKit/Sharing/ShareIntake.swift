import CoreGraphics
import Foundation

/// One item a sharing app handed over, as the extension read it.
public enum SharedPayload: Sendable {
    case image(Data)
    case pdf(Data)
    case text(String)
    /// A link; `pageText` is the page's text when the sharing app supplied it (Safari does). The link
    /// itself is never loaded (002-viewing-capture FR-018).
    case link(URL, pageText: String?)
    case unsupported
}

/// What a share becomes (002-viewing-capture FR-006–FR-008, FR-016–FR-018): up to 10 pages to read, how many
/// were skipped, and a message for each kind of item declined. Holds raw sources only; a page is
/// decoded when it is shown, so ten photos are never in memory at once.
public struct ShareBatch: Sendable {
    enum Page: Sendable {
        case image(Data)
        case pdf(PDFPages, index: Int)
        case text(String)
    }

    let pages: [Page]
    /// Images and PDF pages beyond the limit.
    public let skipped: Int
    /// Distinct messages for what was declined, in the order met.
    public let declined: [String]

    public var count: Int { pages.count }

    /// What to read on page `index`; nil if an image cannot be decoded.
    public func source(at index: Int) -> CaptureSource? {
        guard pages.indices.contains(index) else { return nil }
        switch pages[index] {
        case .image(let data): return UprightImage.make(from: data).map(CaptureSource.image)
        case .pdf(let document, let page): return document.image(at: page).map(CaptureSource.image)
        case .text(let text): return .text(text)
        }
    }

    /// Whether page `index` is an image or PDF page (Viewing) rather than text (Reading).
    public func isPicture(at index: Int) -> Bool {
        guard pages.indices.contains(index) else { return false }
        if case .text = pages[index] { return false }
        return true
    }
}

public enum ShareIntake {
    /// Most images and PDF pages read from one share (FR-007).
    public static let pictureLimit = 10
    static let cantReadLink = "Couldn't read that link: literacy never opens links. Share the page from Safari, or select its text."
    static let cantReadPDF = "Couldn't read that PDF."
    static let unsupported = "Only images, PDFs, text and web pages can be read."

    public static func make(_ payloads: [SharedPayload]) -> ShareBatch {
        var pages: [ShareBatch.Page] = []
        var declined: [String] = []
        var pictures = 0
        var skipped = 0
        func decline(_ message: String) { if !declined.contains(message) { declined.append(message) } }
        func addPicture(_ page: ShareBatch.Page) {
            if pictures < pictureLimit { pages.append(page); pictures += 1 } else { skipped += 1 }
        }
        func addText(_ text: String) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { pages.append(.text(trimmed)) }
        }
        for payload in payloads {
            switch payload {
            case .image(let data): addPicture(.image(data))
            case .pdf(let data):
                guard let document = PDFPages(data: data) else { decline(cantReadPDF); continue }
                for index in 0..<document.count { addPicture(.pdf(document, index: index)) }
            case .text(let text): addText(text)
            case .link(_, let pageText):
                if let pageText, !pageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    addText(pageText)
                } else {
                    decline(cantReadLink)
                }
            case .unsupported: decline(unsupported)
            }
        }
        return ShareBatch(pages: pages, skipped: skipped, declined: declined)
    }
}
