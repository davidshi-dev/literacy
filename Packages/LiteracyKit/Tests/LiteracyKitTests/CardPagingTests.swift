import CoreGraphics
import Foundation
import Testing
@testable import LiteracyKit

struct CardPagingTests {
    func passages(_ n: Int) -> [Passage] {
        (0..<n).map { Passage(text: "字\($0)", boundingBox: CGRect(x: 0, y: 0, width: 0.1, height: 0.02)) }
    }

    @Test func pagesOfTenBelowTheBusyThreshold() {
        let paging = CardPaging(passages: 25)
        #expect(paging.pageSize == 10 && paging.pageCount == 3)
        #expect(paging.slice(passages(25), page: 2).count == 5)
    }

    @Test func busyScreensGetSmallerPagesAndCrops() {
        let busy = CardPaging(passages: 75)
        #expect(busy.pageSize < CardPaging(passages: 10).pageSize)
        #expect(busy.cropLongSide < CardPaging(passages: 10).cropLongSide)
        #expect(busy.pageCount == 15)
    }

    @Test func noPassagesIsOnePage() {
        #expect(CardPaging(passages: 0).pageCount == 1)
        #expect(CardPaging(passages: 0).clamped(3) == 0)
    }

    @Test func firstPageReadyNeedsOnlyTheFirstPagesPassages() {
        let kept = passages(25)
        let first = Set(kept.prefix(10).map(\.id))
        #expect(CardPaging.firstPageReady(kept: kept, prepared: first))
        #expect(!CardPaging.firstPageReady(kept: kept, prepared: Set(kept.prefix(9).map(\.id))))
    }

    @Test func aReplacedOrExpiredCaptureIsNotCurrent() {
        var ids = CardCaptureID()
        let first = ids.begin()
        #expect(ids.status(of: first) == .current)
        let second = ids.begin()
        #expect(ids.status(of: first) == .replaced)
        #expect(ids.status(of: second) == .current)
        ids.expire()
        #expect(ids.status(of: second) == .expired)
        #expect(ids.status(of: first) == .replaced || ids.status(of: first) == .expired)
    }
}
