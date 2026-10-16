import XCTest

/// 009-capture-card: what the overlay looks like after the card's "Open in literacy". The system's card does not run
/// on the simulator, so `-uitest-card-open` stands in for the card and ends where its Open does
/// (`App/Testing/UITestProfile`).
@MainActor
final class CaptureCardFlowsUITests: CaptureFlowTestCase {
    /// Story 1: the overlay opened from the card shows the capture with no close button; any other way in keeps it.
    func test01_theOverlayOpenedFromTheCardHasNoCloseButton() throws {
        let path = try fixture(.chinese)
        let app = launch(capture: nil, extra: ["-uitest-card-open", path, "-uitest-present", path])
        let open = app.buttons["open-from-card"]
        XCTAssertTrue(open.waitForExistence(timeout: 15), "the card stand-in is there")
        open.tap()
        XCTAssertTrue(app.buttons["EN: 辅助功能"].waitForExistence(timeout: 20), "the overlay shows the card's capture")
        XCTAssertTrue(app.buttons["Show Original"].exists, "with its other controls")
        XCTAssertFalse(app.buttons["Close"].exists, "and no close button")
        shot("overlay-from-card")

        // The same capture through the screenshot path replaces it and keeps Close.
        app.buttons["present-capture"].tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 20), "every other overlay keeps its close button")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Close"].waitForNonExistence(timeout: 5), "and Close leaves the overlay")
    }

    /// Story 1 (#11): once the source app has been in front, literacy opens on To Learn, not on the card's capture.
    /// The words were collected already and are listed once; an overlay opened any other way survives the same round trip.
    func test02_afterTheSourceAppWasInFrontLiteracyOpensOnToLearn() throws {
        let path = try fixture(.chinese)
        let app = launch(capture: nil, extra: ["-uitest-card-open", path, "-uitest-present", path])
        XCTAssertTrue(app.buttons["open-from-card"].waitForExistence(timeout: 15), "the card stand-in is there")
        app.buttons["open-from-card"].tap()
        XCTAssertTrue(app.buttons["EN: 辅助功能"].waitForExistence(timeout: 20), "the overlay shows the card's capture")
        XCTAssertTrue(app.buttons["Show Original"].waitForExistence(timeout: 20), "and has finished collecting")

        leaveAndReturn(app)
        XCTAssertTrue(toLearn(app).waitForExistence(timeout: 10), "literacy opens on To Learn")
        XCTAssertFalse(app.buttons["Show Original"].exists, "not on the card's capture")
        let word = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "中心,")).firstMatch
        XCTAssertTrue(word.waitForExistence(timeout: 10), "the collected word is listed")
        XCTAssertTrue(word.label.hasSuffix("1×"), "once, seen once: \(word.label)")

        // An overlay opened another way is still there after the same round trip.
        app.buttons["present-capture"].tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 20), "the screenshot overlay is up")
        leaveAndReturn(app)
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 10), "it survives the round trip")
        XCTAssertFalse(toLearn(app).exists)
    }

    private func toLearn(_ app: XCUIApplication) -> XCUIElement {
        app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'To Learn'")).firstMatch
    }

    /// The source app in front: the home screen stands in for it. Each wait is bounded.
    private func leaveAndReturn(_ app: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "literacy went to the background")
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), "literacy is back in front")
    }
}
