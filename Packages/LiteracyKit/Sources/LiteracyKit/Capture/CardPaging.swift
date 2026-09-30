import Foundation

/// How the capture card splits a capture's kept passages into pages (009-capture-card FR-020, FR-021),
/// and when its first page can be shown.
public struct CardPaging: Equatable, Sendable {
    /// Passages per page; a busy screen gets smaller pages and crops so the archived card stays small.
    /// 30+ passages came back blank on device with pages of 10; the real limit is still to be measured (009 T003).
    public static let busyThreshold = 30
    public static let pageSize = 10
    public static let busyPageSize = 5
    public static let cropLongSide = 450
    public static let busyCropLongSide = 300

    public let passages: Int

    public init(passages: Int) {
        self.passages = passages
    }

    public var isBusy: Bool { passages >= Self.busyThreshold }
    public var pageSize: Int { isBusy ? Self.busyPageSize : Self.pageSize }
    public var cropLongSide: Int { isBusy ? Self.busyCropLongSide : Self.cropLongSide }
    public var pageCount: Int { max(1, (passages + pageSize - 1) / pageSize) }

    public func clamped(_ page: Int) -> Int { min(max(page, 0), pageCount - 1) }

    /// The passages on `page` (0-based), in order.
    public func slice<T>(_ items: [T], page: Int) -> [T] {
        Array(items.dropFirst(clamped(page) * pageSize).prefix(pageSize))
    }

    /// True once every passage on the first page has its crop and reading prepared.
    public static func firstPageReady(kept: [Passage], prepared: Set<Passage.ID>) -> Bool {
        let paging = CardPaging(passages: kept.count)
        return paging.slice(kept, page: 0).allSatisfy { prepared.contains($0.id) }
    }
}

/// Which capture the card currently shows, so a card's Open and page buttons act on their own
/// capture only (009-capture-card FR-022).
public struct CardCaptureID: Equatable, Sendable {
    public enum Status: Equatable, Sendable { case current, replaced, expired }

    private var current: UUID?
    private var expired = false

    public init() {}

    /// A new capture replaces the card's previous one.
    public mutating func begin() -> UUID {
        let id = UUID()
        current = id
        expired = false
        return id
    }

    /// The current capture's screenshot was dropped.
    public mutating func expire() {
        current = nil
        expired = true
    }

    public func status(of id: UUID?) -> Status {
        if let id, id == current { return .current }
        return expired && current == nil ? .expired : .replaced
    }
}
