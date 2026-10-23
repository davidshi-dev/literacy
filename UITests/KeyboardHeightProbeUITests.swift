import XCTest

/// Phone only, the check for spec 004 Story 2's height on every showing (research R29, iOS 26 bug workaround): our
/// keyboard shown first in a freshly launched Notes, then reached with the globe key, then the same field dismissed and
/// tapped again. Each step keeps a screenshot in the result bundle (a phone's `/tmp` can't be read from the Mac), named
/// with our view's own height; the keyboard's top edge on them is what to compare. Run with
/// `tools/device_probe.sh <label> KeyboardHeightProbeUITests`. Skipped on the simulator, which doesn't add the space.
final class KeyboardHeightProbeUITests: XCTestCase {
    func testNotes() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Phone only: the simulator doesn't add the iOS 26 space (R29)")
        #else
        executionTimeAllowance = 240
        let notes = XCUIApplication(bundleIdentifier: "com.apple.mobilenotes")
        // Ours becomes the current keyboard, so the relaunches below show it fresh, without a switch.
        relaunchAndTapSearch(notes)
        showOurs(notes)
        snap("0-switched", notes)
        relaunchAndTapSearch(notes)
        snap("1-fresh", notes)
        awayAndBack(notes)
        snap("2-globe", notes)
        relaunchAndTapSearch(notes)
        snap("3-fresh-again", notes)
        awayAndBack(notes)
        snap("4-globe-again", notes)
        // The same field again after the keyboard was dismissed: Notes' cancel button ends the search.
        let cancel = ["Cancel", "Close", "Clear"].lazy.map { notes.buttons[$0].firstMatch }.first { $0.exists }
        cancel?.tap()
        _ = ours(notes).waitForNonExistence(timeout: 3)
        tapSearch(notes)
        _ = ours(notes).waitForExistence(timeout: 3)
        snap("5-dismissed-retapped", notes)
        #endif
    }

    private func relaunchAndTapSearch(_ notes: XCUIApplication) {
        notes.terminate()
        notes.launch()
        tapSearch(notes)
    }

    private func awayAndBack(_ app: XCUIApplication) {
        globe(app)
        _ = ours(app).waitForNonExistence(timeout: 3)
        showOurs(app)
    }

    /// Back to a screen with Notes' search field (at most three steps back), then taps it.
    private func tapSearch(_ notes: XCUIApplication) {
        let search = notes.searchFields.firstMatch
        for _ in 0..<3 where !search.waitForExistence(timeout: 2) {
            let back = notes.navigationBars.buttons["BackButton"].firstMatch
            if back.exists { back.tap() }
        }
        XCTAssertTrue(search.waitForExistence(timeout: 5), "Notes shows no search field")
        search.tap()
    }

    /// Our keyboard's debug element, readable from the host.
    private func ours(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["keyboard-size"].firstMatch
    }

    /// The globe in the system strip under the keyboard, bottom left (iPhone 18 Pro Max, 440 x 956 pt).
    private func globePoint(_ app: XCUIApplication) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 42, dy: 915))
    }

    private func globe(_ app: XCUIApplication) { globePoint(app).tap() }

    /// A tap on the globe only swaps the two most recent keyboards, so after one tap ours is picked from the globe's
    /// long-press list.
    private func showOurs(_ app: XCUIApplication) {
        if ours(app).waitForExistence(timeout: 3) { return }
        globe(app)
        if ours(app).waitForExistence(timeout: 3) { return }
        globePoint(app).press(forDuration: 1)
        let item = app.descendants(matching: .any)["Chinese (Simplified) — Literacy"].firstMatch
        if item.waitForExistence(timeout: 2) {
            item.tap()
        } else {
            // Where the list shows it (last row, above the layout buttons) on this phone.
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 150, dy: 783)).tap()
        }
        XCTAssertTrue(ours(app).waitForExistence(timeout: 5), "our keyboard never came up")
    }

    /// Once the keyboard has stopped moving, a screenshot in the result bundle named with our view's height.
    private func snap(_ name: String, _ app: XCUIApplication) {
        let element = ours(app)
        if element.exists { settle(element) }
        let height = element.exists ? (element.value as? String) ?? "?" : "none"
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "\(name)-view\(height)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
