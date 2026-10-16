import CoreGraphics
import Foundation

/// One item a sharing app handed over, as the extension read it.
public enum SharedPayload: Sendable {
    case image(Data)
    case pdf(Data)
    case text(String)
    /// A link; `pageText` is the page's text when the sharing app supplied it (Safari does). The link
    /// itself is never loaded.
    case link(URL, pageText: String?)
    case unsupported
    /// Pictures (images, PDF pages) not loaded because the share was already full.
    case skipped(Int)
}

/// What a share becomes: up to 10 pages to read, how many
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

    /// What the owner is told about the pictures skipped and the items declined; nil when there is nothing to say.
    public var notice: String? {
        let lines = (skipped > 0 ? ["Read the first \(ShareIntake.pictureLimit); skipped \(skipped)."] : []) + declined
        return lines.isEmpty ? nil : lines.joined(separator: " ")
    }

    /// What to read on page `index`; nil if an image cannot be decoded.
    public func source(at index: Int) -> CaptureSource? {
        guard pages.indices.contains(index) else { return nil }
        switch pages[index] {
        case .image(let data): return UprightImage.make(from: data).map(CaptureSource.image)
        case .pdf(let document, let page): return document.image(at: page).map(CaptureSource.image)
        case .text(let text): return .text(text)
        }
    }
}

public enum ShareIntake {
    /// Most images and PDF pages read from one share.
    public static let pictureLimit = 10
    static let cantReadLink = "Couldn't read that link: literacy never opens links. Share the page from Safari, or select its text."
    static let cantReadPDF = "Couldn't read that PDF."
    static let unsupported = "Only images, PDFs, text and web pages can be read."

    /// Loads `count` shared items one at a time through `load`, which is told how many pictures are still wanted
    /// and returns `.skipped(n)` for a picture it did not read once that is 0. Only what is shown is read.
    public static func load(count: Int, _ load: (_ index: Int, _ picturesLeft: Int) async -> SharedPayload) async -> [SharedPayload] {
        var payloads: [SharedPayload] = []
        var left = pictureLimit
        for index in 0..<count {
            let payload = await load(index, left)
            switch payload {
            case .image: left -= 1
            case .pdf(let data): left -= PDFPages(data: data)?.count ?? 0
            default: break
            }
            left = max(left, 0)
            payloads.append(payload)
        }
        return payloads
    }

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
            case .skipped(let count): skipped += count
            }
        }
        return ShareBatch(pages: pages, skipped: skipped, declined: declined)
    }
}
