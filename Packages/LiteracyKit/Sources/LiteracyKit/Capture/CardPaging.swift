import Foundation

/// How the capture card splits kept passages into pages, and when the first page can show.
public struct CardPaging: Equatable, Sendable {
    /// Passages per page. A busy screen gets smaller pages and crops, so the archived card stays small.
    /// Pages of 10 came back blank on device with 30+ passages. The real limit is not measured.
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

    /// True when every passage on the first page has its crop and reading.
    public static func firstPageReady(kept: [Passage], prepared: Set<Passage.ID>) -> Bool {
        let paging = CardPaging(passages: kept.count)
        return paging.slice(kept, page: 0).allSatisfy { prepared.contains($0.id) }
    }
}

/// The capture the card shows now, so the card's Open and page buttons act on their own capture only.
public struct CardCaptureID: Equatable, Sendable {
    public enum Status: Equatable, Sendable { case current, replaced, expired }

    private var current: UUID?
    private var expired = false

    public init() {}

    /// A new capture replaces the previous one.
    public mutating func begin() -> UUID {
        let id = UUID()
        current = id
        expired = false
        return id
    }

    /// The screenshot of the current capture is dropped.
    public mutating func expire() {
        current = nil
        expired = true
    }

    public func status(of id: UUID?) -> Status {
        if let id, id == current { return .current }
        return expired && current == nil ? .expired : .replaced
    }
}
