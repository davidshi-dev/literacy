import CoreGraphics
import Testing
@testable import LiteracyKit

struct PassageOverlayLayoutTests {
    private func passage(_ text: String, x: CGFloat, y: CGFloat, h: CGFloat = 0.05) -> Passage {
        Passage(text: text, boundingBox: CGRect(x: x, y: y, width: 0.2, height: h))
    }

    @Test func readsTopToBottomThenLeftToRight() {
        let a = passage("a", x: 0.6, y: 0.10)
        let b = passage("b", x: 0.1, y: 0.11)   // same row as a, slightly lower
        let c = passage("c", x: 0.1, y: 0.40)
        let d = passage("d", x: 0.1, y: 0.05)
        let order = PassageOverlayLayout.readingOrder([c, a, d, b], box: \.boundingBox).map(\.text)
        #expect(order == ["d", "b", "a", "c"])
    }

    @Test func emptyAndSingle() {
        #expect(PassageOverlayLayout.readingOrder([Passage](), box: \.boundingBox).isEmpty)
        #expect(PassageOverlayLayout.readingOrder([passage("a", x: 0, y: 0)], box: \.boundingBox).count == 1)
    }

    // MARK: Growing, then shrinking, then truncating (001 Story 10)

    private let screen = CGRect(x: 0, y: 0, width: 400, height: 800)
    /// Text that needs `lines` lines of 1.25 × size points: a stand-in for measuring.
    private func tall(lines: CGFloat) -> (CGFloat) -> CGFloat { { size in lines * size * 1.25 } }

    @Test func roomIsBoundedByTheNextPassageBelowAndTheScreenEdge() {
        let boxes = [CGRect(x: 10, y: 100, width: 200, height: 30),
                     CGRect(x: 50, y: 200, width: 100, height: 30),    // overlaps the first horizontally, below it
                     CGRect(x: 250, y: 150, width: 100, height: 30),   // beside it: no limit
                     CGRect(x: 10, y: 770, width: 200, height: 30)]    // ends at the screen's edge
        let room = PassageOverlayLayout.rooms(for: boxes, in: screen)
        #expect(room[0] == 70)    // 200 - 130
        #expect(room[1] == 540)   // to the box at 770: 770 - 230
        #expect(room[2] == 620)
        #expect(room[3] == 0)
    }

    @Test func roomIsNeverNegativeForBoxesThatAlreadyOverlapOrStickOut() {
        let boxes = [CGRect(x: 0, y: 100, width: 100, height: 60),
                     CGRect(x: 0, y: 130, width: 100, height: 60),
                     CGRect(x: 0, y: 780, width: 100, height: 40)]   // past the bottom
        #expect(PassageOverlayLayout.rooms(for: boxes, in: screen) == [0, 590, 0])
    }

    @Test func aBoxBelowAContainingBoxDoesNotGrowIntoIt() {
        let boxes = [CGRect(x: 0, y: 100, width: 100, height: 300),
                     CGRect(x: 0, y: 150, width: 100, height: 30)]   // inside the first, which ends lower
        #expect(PassageOverlayLayout.rooms(for: boxes, in: screen)[1] == 0)
    }

    @Test func boxesGrowOnlyToTheBottomOfWhatIsVisible() {
        // A picture 3000 tall in a view showing 700, 50 of it under an overlay: a box near the end grows no further.
        let bounds = PassageOverlayLayout.growthBounds(content: CGSize(width: 400, height: 3000),
                                                       visibleHeight: 700, reservedBottom: 50)
        #expect(bounds == CGRect(x: 0, y: 0, width: 400, height: 650))
        let boxes = [CGRect(x: 0, y: 600, width: 100, height: 20), CGRect(x: 0, y: 900, width: 100, height: 20)]
        #expect(PassageOverlayLayout.rooms(for: boxes, in: bounds) == [30, 0])
        // A short picture keeps its own bottom, and a tiny view never gives a negative size.
        #expect(PassageOverlayLayout.growthBounds(content: CGSize(width: 400, height: 500),
                                                  visibleHeight: 700, reservedBottom: 50).height == 500)
        #expect(PassageOverlayLayout.growthBounds(content: CGSize(width: 400, height: 500),
                                                  visibleHeight: 20, reservedBottom: 50).height == 0)
    }

    @Test func boxesDoNotChangeWhenTheChipAppearsOrHides() {
        // The chip is measured from the start (50), shows, and hides (measured 0): the reserve, so the rooms, stay put.
        let boxes = [CGRect(x: 0, y: 600, width: 100, height: 20)]
        func rooms(_ reserved: CGFloat) -> [CGFloat] {
            let bounds = PassageOverlayLayout.growthBounds(content: CGSize(width: 400, height: 3000),
                                                           visibleHeight: 700, reservedBottom: reserved)
            return PassageOverlayLayout.rooms(for: boxes, in: bounds)
        }
        var reserved: CGFloat = 0
        var seen: [[CGFloat]] = []
        for measured in [50, 50, 0, 0] as [CGFloat] {   // sizer, chip shown, chip hidden
            reserved = PassageOverlayLayout.reserve(reserved, measured: measured)
            seen.append(rooms(reserved))
        }
        #expect(Set(seen) == [[30]])
        #expect(PassageOverlayLayout.reserve(50, measured: 80) == 80)
    }

    @Test func textThatFitsDoesNotGrowOrShrink() {
        let fit = PassageOverlayLayout.fit(boxHeight: 60, room: 100, fontSize: 17, textHeight: tall(lines: 2))   // 42.5
        #expect(fit == .init(height: 60, fontSize: 17, truncated: false))
    }

    @Test func longerTextGrowsTheBoxIntoTheFreeSpaceFirst() {
        let fit = PassageOverlayLayout.fit(boxHeight: 30, room: 100, fontSize: 17, textHeight: tall(lines: 5))   // 106.25
        #expect(fit.fontSize == 17)
        #expect(abs(fit.height - 106.25) < 1e-9)
        #expect(!fit.truncated)
    }

    @Test func thenTheTextShrinksToFitTheFullGrownBox() {
        let fit = PassageOverlayLayout.fit(boxHeight: 30, room: 70, fontSize: 17, textHeight: tall(lines: 5))   // room 100
        #expect(fit.height == 100)
        #expect(fit.fontSize < 17 && fit.fontSize >= 11)
        #expect(tall(lines: 5)(fit.fontSize) <= 100)
        #expect(!fit.truncated)
        #expect(fit.fontSize > 15.5)   // the largest size that fits, within the search's step: 100 / 6.25 = 16
    }

    @Test func onlyAtTheFloorDoesItTruncate() {
        let fit = PassageOverlayLayout.fit(boxHeight: 30, room: 20, fontSize: 17, textHeight: tall(lines: 5))   // 5 × 13.75 = 68.75 > 50
        #expect(fit == .init(height: 50, fontSize: 11, truncated: true))
    }

    @Test func atTheLargestTextSizesTheFloorStaysElevenPoints() {
        for size in [28, 34, 41, 50] as [CGFloat] {
            let fit = PassageOverlayLayout.fit(boxHeight: 30, room: 40, fontSize: size, textHeight: tall(lines: 12))
            #expect(fit.fontSize == 11 && fit.truncated)
            #expect(fit.height == 70)
        }
        // Text already below the floor is never scaled up.
        #expect(PassageOverlayLayout.fit(boxHeight: 10, room: 0, fontSize: 9, textHeight: tall(lines: 3)).fontSize == 9)
    }

    @Test func aGrownBoxNeverReachesTheNeighbourOrTheScreenEdge() {
        let boxes = [CGRect(x: 10, y: 100, width: 200, height: 30),
                     CGRect(x: 10, y: 160, width: 200, height: 30),
                     CGRect(x: 10, y: 760, width: 200, height: 30)]
        let rooms = PassageOverlayLayout.rooms(for: boxes, in: screen)
        let grown = boxes.indices.map { i -> CGRect in
            let fit = PassageOverlayLayout.fit(boxHeight: boxes[i].height, room: rooms[i], fontSize: 17, textHeight: tall(lines: 20))
            return CGRect(x: boxes[i].minX, y: boxes[i].minY, width: boxes[i].width, height: fit.height)
        }
        for i in grown.indices {
            #expect(screen.contains(grown[i]))
            for j in grown.indices where j != i { #expect(!grown[i].intersects(grown[j])) }
        }
    }

    /// Latency: the room is worked out once per layout from the boxes alone, and a passage's fit asks
    /// for the text's height a handful of times, never per frame.
    @Test func layoutCostIsBounded() {
        let boxes = (0..<200).map { CGRect(x: CGFloat($0 % 2) * 150, y: CGFloat($0 / 2) * 8, width: 140, height: 7) }
        let start = ContinuousClock.now
        let rooms = PassageOverlayLayout.rooms(for: boxes, in: CGRect(x: 0, y: 0, width: 400, height: 1000))
        #expect(rooms.count == 200)
        #expect(ContinuousClock.now - start < .milliseconds(100))
        var calls = 0
        _ = PassageOverlayLayout.fit(boxHeight: 30, room: 5, fontSize: 17) { size in calls += 1; return 6 * size * 1.25 }
        #expect(calls <= 10)
        calls = 0
        _ = PassageOverlayLayout.fit(boxHeight: 60, room: 5, fontSize: 17) { size in calls += 1; return 2 * size }
        #expect(calls == 1)   // fits: one measurement
    }

    @Test func measuringLeavesASafetyMarginSoAnEdgeLineWrapsInTheMeasurementFirst() {
        #expect(PassageOverlayLayout.measuringWidth(forBoxWidth: 200) < 196)
        #expect(PassageOverlayLayout.measuringWidth(forBoxWidth: 0) == 1)
    }

    @Test func theLineLimitIsWhatFitsNeverMoreAndAtLeastOne() {
        // 3 measured lines of 20 pt: the limit is 3, so a 4th wrapped line ends in "…" rather than clipping.
        #expect(PassageOverlayLayout.lineLimit(forHeight: 60, lineHeight: 20) == 3)
        #expect(PassageOverlayLayout.lineLimit(forHeight: 79, lineHeight: 20) == 3)
        #expect(PassageOverlayLayout.lineLimit(forHeight: 5, lineHeight: 20) == 1)
        #expect(PassageOverlayLayout.lineLimit(forHeight: 50, lineHeight: 0) == 1)
    }

    @Test func aSmallTruncatedBoxNeverCutsASecondLineMidLine() {
        // At the 11 pt floor a line is about 13.1 pt: 20 pt and 26 pt hold one whole line, 27 pt holds two.
        #expect(PassageOverlayLayout.lineLimit(forHeight: 20, lineHeight: 13.1) == 1)
        #expect(PassageOverlayLayout.lineLimit(forHeight: 26, lineHeight: 13.1) == 1)
        #expect(PassageOverlayLayout.lineLimit(forHeight: 27, lineHeight: 13.1) == 2)
    }
}
