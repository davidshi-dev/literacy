import ObjectiveC
import XCTest

/// SC-013 on the simulator: a burst of 100 keys, and two fingers at once, reach the keyboard's composition
/// complete. Runs in the app's keyboard test host like the other flows (`KeyboardHostTestCase`).
final class KeyboardTouchUITests: KeyboardHostTestCase {
    /// What the bar shows as typed, as letters only (the bar spaces the syllables).
    private var typed: String {
        id("typed-line").label.filter(\.isLetter)
    }

    /// 100 keys 30 ms apart, sent as one gesture: faster than the driver can tap, as a burst of typing is.
    func testBurst() throws {
        let letters = Array("qwertyuiopasdfghjklzxcvbnm")
        let spots = Dictionary(uniqueKeysWithValues: letters.map { ($0, point(of: String($0))) })
        var expected = ""
        var fingers: [(point: CGPoint, down: TimeInterval, up: TimeInterval)] = []
        for index in 0..<100 {
            let letter = letters[(index * 7) % letters.count]
            expected.append(letter)
            fingers.append((spots[letter]!, Double(index) * 0.03, Double(index) * 0.03 + 0.015))
        }
        try touch(fingers)
        waitFor(id("typed-line"), "something was typed")
        XCTAssertEqual(typed, expected, "all 100 keys, in order")
    }

    /// Two fingers on the glass at once, which XCUITest's public API can't send: each finger is
    /// `(point, down, up)` with times in seconds from the start of the gesture. Uses XCTest's private
    /// event synthesis, so it lives here in test code only.
    func touch(_ fingers: [(point: CGPoint, down: TimeInterval, up: TimeInterval)]) throws {
        typealias InitPath = @convention(c) (AnyObject, Selector, CGPoint, TimeInterval) -> AnyObject
        typealias InitRecord = @convention(c) (AnyObject, Selector, NSString, Int) -> AnyObject
        typealias AddDouble = @convention(c) (AnyObject, Selector, TimeInterval) -> Void
        func make(_ name: String) throws -> AnyObject {
            let cls = try XCTUnwrap(NSClassFromString(name))
            return try XCTUnwrap((cls as AnyObject).perform(NSSelectorFromString("alloc"))?.takeUnretainedValue())
        }
        let recordInit = NSSelectorFromString("initWithName:interfaceOrientation:")
        let record = unsafeBitCast(class_getMethodImplementation(NSClassFromString("XCSynthesizedEventRecord"), recordInit),
                                   to: InitRecord.self)(try make("XCSynthesizedEventRecord"), recordInit, "fingers", 1)
        for finger in fingers {
            let pathInit = NSSelectorFromString("initForTouchAtPoint:offset:")
            let path = unsafeBitCast(class_getMethodImplementation(NSClassFromString("XCPointerEventPath"), pathInit),
                                     to: InitPath.self)(try make("XCPointerEventPath"), pathInit, finger.point, finger.down)
            let lift = NSSelectorFromString("liftUpAtOffset:")
            unsafeBitCast(class_getMethodImplementation(NSClassFromString("XCPointerEventPath"), lift),
                          to: AddDouble.self)(path, lift, finger.up)
            _ = record.perform(NSSelectorFromString("addPointerEventPath:"), with: path)
        }
        let done = expectation(description: "touches sent")
        let completion: @convention(block) (Bool, NSError?) -> Void = { _, _ in done.fulfill() }
        let synthesizer = try XCTUnwrap((XCUIDevice.shared as NSObject).value(forKey: "eventSynthesizer") as? NSObject)
        _ = synthesizer.perform(NSSelectorFromString("synthesizeEvent:completion:"), with: record,
                                with: unsafeBitCast(completion, to: AnyObject.self))
        wait(for: [done], timeout: 10)
    }

    /// Two thumbs land together and the second lifts first: every key is entered once, with none lost or
    /// doubled. Which of two fingers that land in the same instant is first is up to the driver, so the
    /// order inside a pair is not checked here; landing order is covered by `KeyHitTesterTests` and
    /// `KeyboardInputTests`. (Fingers landing at different times aren't used: the simulator's synthesizer
    /// sends a stray extra tap for a finger that lands after the first.)
    func testOverlappingTouches() throws {
        let letters = ["q", "p", "a", "l", "z", "m", "e", "i", "d", "k", "w", "o", "s", "j", "x", "n"]
        let points = Dictionary(uniqueKeysWithValues: letters.map { ($0, point(of: $0)) })
        for pair in stride(from: 0, to: letters.count, by: 2) {
            try touch([(points[letters[pair]]!, 0, 0.14), (points[letters[pair + 1]]!, 0, 0.08)])
        }
        waitFor(id("typed-line"), "something was typed")
        let composed = Array(typed)
        XCTAssertEqual(composed.count, letters.count, "no key lost or doubled: \(typed)")
        for pair in stride(from: 0, to: letters.count, by: 2) {
            XCTAssertEqual(Set(composed[pair...pair + 1]), Set(letters[pair...pair + 1].map { Character($0) }),
                           "pair \(pair / 2) in order of the pairs: \(typed)")
        }
    }
}
