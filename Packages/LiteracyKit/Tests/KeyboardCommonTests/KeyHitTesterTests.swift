import CoreGraphics
import Testing
@testable import KeyboardCommon
@testable import LiteracyKit

/// 004-keyboard-translate-and-capture FR-030–FR-032, SC-013.
struct KeyHitTesterTests {
    typealias Event = KeyHitTester.Event

    /// Two rows of 40 x 40 keys with 6 pt between keys and 11 pt between rows, 6 pt side margins,
    /// in a 300 x 120 area: q w e on the top row, a s delete below, so delete acts on landing.
    static let q = CGRect(x: 6, y: 5, width: 40, height: 40)
    static let w = CGRect(x: 52, y: 5, width: 40, height: 40)
    static let a = CGRect(x: 6, y: 56, width: 40, height: 40)
    static let s = CGRect(x: 52, y: 56, width: 40, height: 40)
    static let del = CGRect(x: 254, y: 56, width: 40, height: 40)
    static let p = CGRect(x: 254, y: 5, width: 40, height: 40)
    static let bounds = CGRect(x: 0, y: 0, width: 300, height: 120)

    func tester() -> KeyHitTester {
        KeyHitTester(keys: [
            .init(key: .letter("q"), frame: Self.q), .init(key: .letter("w"), frame: Self.w),
            .init(key: .letter("p"), frame: Self.p),
            .init(key: .letter("a"), frame: Self.a), .init(key: .letter("s"), frame: Self.s),
            .init(key: .delete, frame: Self.del),
        ], bounds: Self.bounds)
    }

    func centre(_ rect: CGRect) -> CGPoint { CGPoint(x: rect.midX, y: rect.midY) }

    // MARK: Which key

    @Test func aPointOnAKeyIsThatKey() {
        #expect(tester().key(at: centre(Self.w)) == .letter("w"))
    }

    @Test func aPointInTheGapBetweenKeysBelongsToTheNearerKey() {
        #expect(tester().key(at: CGPoint(x: 48, y: 25)) == .letter("q"))
        #expect(tester().key(at: CGPoint(x: 50, y: 25)) == .letter("w"))
    }

    @Test func aPointInTheGapBetweenRowsBelongsToTheNearerRow() {
        #expect(tester().key(at: CGPoint(x: 26, y: 48)) == .letter("q"))
        #expect(tester().key(at: CGPoint(x: 26, y: 53)) == .letter("a"))
    }

    @Test func theMarginsAtTheEdgesBelongToTheNearestKey() {
        #expect(tester().key(at: CGPoint(x: 0, y: 25)) == .letter("q"))
        #expect(tester().key(at: CGPoint(x: 299, y: 25)) == .letter("p"))
        #expect(tester().key(at: CGPoint(x: 299, y: 117)) == .delete)
        #expect(tester().key(at: CGPoint(x: 0, y: 0)) == .letter("q"))
    }

    @Test func aPointOutsideTheKeyAreaIsNoKey() {
        #expect(tester().key(at: CGPoint(x: 150, y: -10)) == nil)
        #expect(tester().key(at: CGPoint(x: 150, y: 130)) == nil)
    }

    @Test func everyPointOfTheAreaIsSomeKey() {
        let tester = tester()
        for x in stride(from: 0.0, to: 300, by: 1.5) {
            for y in stride(from: 0.0, to: 120, by: 1.5) {
                #expect(tester.key(at: CGPoint(x: x, y: y)) != nil)
            }
        }
    }

    // MARK: One finger

    @Test func aLetterIsPressedOnLandingAndEnteredWhenTheFingerLifts() {
        var tester = tester()
        #expect(tester.began(1, at: centre(Self.q)) == [.press(touch: 1, key: .letter("q"))])
        #expect(tester.ended(1, at: centre(Self.q)) == [.release(touch: 1, key: .letter("q")),
                                                        .enter(touch: 1, key: .letter("q"))])
    }

    @Test func slidingToANeighbourChangesTheKeyEnteredOnLift() {
        var tester = tester()
        _ = tester.began(1, at: centre(Self.q))
        #expect(tester.moved(1, to: centre(Self.w)) == [.release(touch: 1, key: .letter("q")),
                                                        .press(touch: 1, key: .letter("w"))])
        #expect(tester.moved(1, to: CGPoint(x: Self.w.midX + 3, y: Self.w.midY)) == [])
        #expect(tester.ended(1, at: centre(Self.w)) == [.release(touch: 1, key: .letter("w")),
                                                        .enter(touch: 1, key: .letter("w"))])
    }

    @Test func theKeyUnderTheFingerWhenItLiftsIsTheOneEntered() {
        var tester = tester()
        _ = tester.began(1, at: centre(Self.q))
        #expect(tester.ended(1, at: centre(Self.w)).last == .enter(touch: 1, key: .letter("w")))
    }

    @Test func slidingOffTheKeyboardCancelsAndLiftingEntersNothing() {
        var tester = tester()
        _ = tester.began(1, at: centre(Self.q))
        #expect(tester.moved(1, to: CGPoint(x: 150, y: -60)) == [.release(touch: 1, key: .letter("q"))])
        #expect(tester.ended(1, at: CGPoint(x: 150, y: -60)) == [])
        #expect(!tester.isHeld(1))
    }

    @Test func aSystemCancelReleasesWithoutEntering() {
        var tester = tester()
        _ = tester.began(1, at: centre(Self.q))
        #expect(tester.cancelled(1) == [.release(touch: 1, key: .letter("q"))])
        #expect(tester.cancelled(1) == [])
    }

    @Test func aLandingOutsideTheKeyAreaIsIgnored() {
        var tester = tester()
        #expect(tester.began(1, at: CGPoint(x: 150, y: -40)) == [])
        #expect(tester.ended(1, at: CGPoint(x: 150, y: -40)) == [])
    }

    @Test func aKeyThatActsOnLandingEntersAtOnceAndNothingOnLift() {
        var tester = tester()
        #expect(tester.began(1, at: centre(Self.del)) == [.press(touch: 1, key: .delete),
                                                          .enter(touch: 1, key: .delete)])
        #expect(tester.isHeld(1))
        // A finger wobbling off it while held changes nothing.
        #expect(tester.moved(1, to: centre(Self.s)) == [])
        #expect(tester.ended(1, at: centre(Self.s)) == [.release(touch: 1, key: .delete)])
        #expect(!tester.isHeld(1))
    }

    // MARK: Two fingers

    @Test func overlappingFingersEnterInTheOrderTheyLandedWhicheverLiftsFirst() {
        var tester = tester()
        _ = tester.began(1, at: centre(Self.q))
        _ = tester.began(2, at: centre(Self.w))
        // The second finger lifts first; its key waits for the first finger's.
        #expect(tester.ended(2, at: centre(Self.w)) == [.release(touch: 2, key: .letter("w"))])
        #expect(tester.ended(1, at: centre(Self.q)) == [.release(touch: 1, key: .letter("q")),
                                                        .enter(touch: 1, key: .letter("q")),
                                                        .enter(touch: 2, key: .letter("w"))])
    }

    @Test func fingersAreIndependentWhileHeld() {
        var tester = tester()
        _ = tester.began(1, at: centre(Self.q))
        _ = tester.began(2, at: centre(Self.p))
        #expect(tester.moved(1, to: centre(Self.w)) == [.release(touch: 1, key: .letter("q")),
                                                        .press(touch: 1, key: .letter("w"))])
        #expect(tester.cancelled(2) == [.release(touch: 2, key: .letter("p"))])
        #expect(tester.ended(1, at: centre(Self.w)).last == .enter(touch: 1, key: .letter("w")))
    }

    @Test func aCancelledFingerDoesNotHoldBackTheOnesAfterIt() {
        var tester = tester()
        _ = tester.began(1, at: centre(Self.q))
        _ = tester.began(2, at: centre(Self.w))
        _ = tester.ended(2, at: centre(Self.w))
        #expect(tester.cancelled(1) == [.release(touch: 1, key: .letter("q")), .enter(touch: 2, key: .letter("w"))])
    }

    @Test func aKeyThatActsOnLandingWaitsForAnEarlierFingerSoTheOrderHolds() {
        var tester = tester()
        _ = tester.began(1, at: centre(Self.q))
        #expect(tester.began(2, at: centre(Self.del)) == [.press(touch: 2, key: .delete)])
        #expect(tester.ended(1, at: centre(Self.q)) == [.release(touch: 1, key: .letter("q")),
                                                        .enter(touch: 1, key: .letter("q")),
                                                        .enter(touch: 2, key: .delete)])
    }

    @Test func aBurstEntersEveryKeyOnceInOrder() {
        var tester = tester()
        let keys: [CGRect] = [Self.q, Self.w, Self.a, Self.s, Self.q, Self.p]
        var entered: [KeyboardKey] = []
        // Each finger lands before the previous one lifts.
        for (index, rect) in keys.enumerated() {
            for case .enter(_, let key) in tester.began(index, at: centre(rect)) { entered.append(key) }
            if index > 0 {
                for case .enter(_, let key) in tester.ended(index - 1, at: centre(keys[index - 1])) { entered.append(key) }
            }
        }
        for case .enter(_, let key) in tester.ended(keys.count - 1, at: centre(keys.last!)) { entered.append(key) }
        #expect(entered == [.letter("q"), .letter("w"), .letter("a"), .letter("s"), .letter("q"), .letter("p")])
    }

    @Test func updatedFramesApplyToFingersAlreadyDown() {
        var tester = tester()
        _ = tester.began(1, at: centre(Self.q))
        tester.update(keys: [.init(key: .letter("q"), frame: Self.q), .init(key: .letter("z"), frame: Self.w)])
        #expect(tester.ended(1, at: centre(Self.w)).last == .enter(touch: 1, key: .letter("z")))
    }
}
