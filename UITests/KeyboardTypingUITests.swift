import ObjectiveC
import XCTest

/// SC-013 on the simulator: a burst of 100 keys, and two fingers at once, reach the keyboard's composition
/// complete. Needs the Chinese (Simplified) keyboard enabled in the simulator (`defaults write .GlobalPreferences
/// AppleKeyboards -array "en_US@sw=QWERTY;hw=Automatic" "emoji@sw=Emoji" "com.davidshi.literacy.keyboard"`,
/// with the app installed by `simctl install`, then a reboot). Drives Safari's address field.

@MainActor
final class KeyboardTypingUITests: XCTestCase {
    var safari: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.launch()
        let url = safari.textFields.firstMatch
        _ = url.waitForExistence(timeout: 10)
        url.tap()
        let hint = safari.staticTexts["Hold space to search by meaning"]
        for _ in 0..<4 where !hint.waitForExistence(timeout: 5) {
            // The system keyboard's globe is "Emoji" until a second keyboard is enabled.
            let globe = safari.buttons.matching(NSPredicate(format: "label IN {'Next keyboard', 'Emoji'}")).firstMatch
            if globe.exists { globe.tap() }
        }
        XCTAssertTrue(hint.exists, "the Literacy keyboard is showing")
        // Let it finish sliding up before any key's position is read.
        var last = CGRect.zero
        for _ in 0..<60 {
            Thread.sleep(forTimeInterval: 0.3)
            let frame = hint.frame
            if frame == last, frame.maxY < safari.frame.height { break }
            last = frame
        }
    }

    func centre(of letter: String) -> XCUICoordinate {
        let frame = safari.staticTexts[letter].frame
        return safari.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY))
    }

    func testBurst() throws {
        let letters = Array("qwertyuiopasdfghjklzxcvbnm")
        let spots = Dictionary(uniqueKeysWithValues: letters.map { ($0, centre(of: String($0))) })
        var expected = ""
        for index in 0..<100 {
            let letter = letters[(index * 7) % letters.count]
            expected.append(letter)
            spots[letter]!.tap()
        }
        XCTAssertTrue(safari.staticTexts[expected].waitForExistence(timeout: 5),
                      "all 100 keys, in order: \(expected)")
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

    func point(of letter: String) -> CGPoint {
        let frame = safari.staticTexts[letter].frame
        return CGPoint(x: frame.midX, y: frame.midY)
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
        let composed = safari.staticTexts.matching(NSPredicate(format: "label MATCHES '[a-z]{6,}'")).firstMatch
        XCTAssertTrue(composed.waitForExistence(timeout: 5), "something was typed")
        let typed = Array(composed.label)
        XCTAssertEqual(typed.count, letters.count, "no key lost or doubled: \(composed.label)")
        for pair in stride(from: 0, to: letters.count, by: 2) {
            XCTAssertEqual(Set(typed[pair...pair + 1]), Set(letters[pair...pair + 1].map { Character($0) }),
                           "pair \(pair / 2) in order of the pairs: \(composed.label)")
        }
    }
}
