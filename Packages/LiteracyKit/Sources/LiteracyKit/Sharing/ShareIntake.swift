import CoreGraphics
import Foundation
import UniformTypeIdentifiers

/// One item a sharing app handed over, as the extension read it.
public enum SharedPayload: Sendable {
    case image(Data)
    case pdf(Data)
    case text(String)
    /// A link; `pageText` is the page's text when the sharing app supplied it (Safari does). The link
    /// itself is never loaded.
    case link(URL, pageText: String?)
    case unsupported
    /// The item did not finish loading in time (likely still downloading from iCloud).
    case timedOut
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
    let decoder: PageDecoder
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
        case .image(let data): return decoder.image(data).map(CaptureSource.image)
        case .pdf(let document, let page): return decoder.pdfPage(document, page).map(CaptureSource.image)
        case .text(let text): return .text(text)
        }
    }
}

/// How a page's source becomes a picture. The one place pages are decoded, so a test can count decodes.
struct PageDecoder: Sendable {
    var image: @Sendable (Data) -> CGImage?
    var pdfPage: @Sendable (PDFPages, Int) -> CGImage?

    static let live = PageDecoder(image: { UprightImage.make(from: $0) }, pdfPage: { $0.image(at: $1) })
}

public enum ShareIntake {
    /// Most images and PDF pages read from one share.
    public static let pictureLimit = 10
    static let cantReadLink = "Couldn't read that link: literacy never opens links. Share the page from Safari, or select its text."
    static let cantReadPDF = "Couldn't read that PDF."
    static let tooSlow = "Couldn't load one item in time. If it's in iCloud, open it in Photos first, then share again."
    static let unsupported = "Only images, PDFs, text and web pages can be read."

    /// What a shared item is, for how long it may take to load.
    public enum Kind: Sendable {
        case picture, text

        /// A PDF or an image is a picture; anything else, or a type not known, is text. The one place that decides.
        public init(_ type: UTType?) {
            self = type.map { $0.conforms(to: .pdf) || $0.conforms(to: .image) } == true ? .picture : .text
        }

        /// The kind of an item before it is loaded, from what its provider registers and its suggested file name.
        /// A file link registers only a URL type, so its name is what tells a PDF or image (that is still
        /// downloading) from text. A provider that says nothing useful is text.
        public init(typeIdentifiers: [String], suggestedName: String?) {
            let named = suggestedName.flatMap { UTType(filenameExtension: URL(fileURLWithPath: $0).pathExtension) }
            let kinds = (typeIdentifiers.map { UTType($0) } + [named]).map(Kind.init)
            self = kinds.contains(.picture) ? .picture : .text
        }
    }

    /// One shared item once it is known what it is: its kind (so its wait) and how to load it, given how many
    /// pictures are still wanted. The kind is decided once, where the item is recognised, and the wait follows it.
    public struct Item: Sendable {
        public var kind: Kind
        public var load: @Sendable (_ picturesLeft: Int) async -> SharedPayload
        public init(kind: Kind, load: @escaping @Sendable (_ picturesLeft: Int) async -> SharedPayload) { self.kind = kind; self.load = load }
    }

    /// How long one shared item may take to load. A local file or text answers at once; one that has not answered
    /// is stuck or still downloading from iCloud (an original picture or PDF takes longer than text), and the share
    /// must not hang on it.
    public struct Timeouts: Sendable {
        public var picture: Duration = .seconds(30)
        public var text: Duration = .seconds(10)
        public init(picture: Duration = .seconds(30), text: Duration = .seconds(10)) { self.picture = picture; self.text = text }
        func of(_ kind: Kind) -> Duration { kind == .picture ? picture : text }
    }

    /// Loads `count` shared items one at a time. `prepare` recognises item `index` (under the text wait) and says
    /// what kind it is; its `load` is told how many pictures are still wanted and returns `.skipped(n)` for a picture
    /// it did not read once that is 0. Only what is shown is read.
    /// An item that takes longer than its kind's timeout is `.timedOut` (its late answer is dropped).
    /// `progress` gets everything loaded so far after each item, so the first page can be shown while the rest load.
    public static func load(count: Int, timeouts: Timeouts = Timeouts(),
                            progress: @MainActor @Sendable ([SharedPayload]) -> Void = { _ in },
                            prepare: @escaping @Sendable (_ index: Int) async -> Item) async -> [SharedPayload] {
        var payloads: [SharedPayload] = []
        var left = pictureLimit
        for index in 0..<count {
            let wanted = left
            let item = await Deadline.run(within: timeouts.text) { await prepare(index) }
            let payload: SharedPayload
            if let item { payload = await Deadline.run(within: timeouts.of(item.kind)) { await item.load(wanted) } ?? .timedOut }
            else { payload = .timedOut }
            switch payload {
            case .image: left -= 1
            case .pdf(let data): left -= PDFPages(data: data)?.count ?? 0
            default: break
            }
            left = max(left, 0)
            payloads.append(payload)
            await progress(payloads)
        }
        return payloads
    }

    static func make(_ payloads: [SharedPayload], decoder: PageDecoder) -> ShareBatch {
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
            case .timedOut: decline(tooSlow)
            case .skipped(let count): skipped += count
            }
        }
        return ShareBatch(pages: pages, decoder: decoder, skipped: skipped, declined: declined)
    }

    public static func make(_ payloads: [SharedPayload]) -> ShareBatch { make(payloads, decoder: .live) }
}
