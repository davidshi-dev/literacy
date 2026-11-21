import XCTest

/// Not a test of the app: the one-time setup of the base simulator that every pool simulator is cloned from
/// (`tools/test.sh`, "base simulator"). It drives the real Settings app, as the owner does, to add this app's keyboard
/// and give it Full Access, because iOS keeps those in state no `simctl` command writes. Run only by `tools/test.sh`;
/// safe to run again (it changes nothing when both are already on).
@MainActor
final class SimSetupUITests: XCTestCase {
    private let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    private let keyboardID = "com.davidshi.literacy.keyboard"

    /// Waits (at most 5 s) until the element's frame stops changing. Settings pushes a page with an animation, and while it
    /// moves the element exists with a frame that has no valid activation point.
    private func waitAtRest(_ match: XCUIElement) {
        var frame = match.frame
        for _ in 0..<10 {
            Thread.sleep(forTimeInterval: 0.5)
            if match.frame == frame { return }
            frame = match.frame
        }
    }

    /// The element with this label or identifier, scrolled into reach and at rest; bounded at 8 swipes, 10 s for it to
    /// exist, and 5 s per check for the page to stop moving. It is at rest before `isHittable` asks, because on iOS 27 that
    /// call fails the test ("Failed to determine hittability ... Activation point invalid") for an element still moving
    /// in with the pushed page, instead of answering false.
    private func reach(_ name: String) -> XCUIElement {
        let match = settings.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ OR identifier == %@", name, name)).firstMatch
        for _ in 0..<8 {
            if match.exists {
                waitAtRest(match)
                if match.isHittable { break }
            }
            settings.swipeUp(velocity: .fast)
        }
        XCTAssertTrue(match.waitForExistence(timeout: 10), "Settings shows \(name)")
        waitAtRest(match)
        return match
    }

    func testAddKeyboardWithFullAccess() throws {
        continueAfterFailure = false
        executionTimeAllowance = 120
        settings.launch()
        // Settings reopens on the page it was left on: go back to its first page.
        for _ in 0..<6 where settings.buttons["BackButton"].exists { settings.buttons["BackButton"].tap() }
        reach("General").tap()
        reach("Keyboard").tap()
        reach("KEYBOARDS").tap()
        if !settings.cells[keyboardID].waitForExistence(timeout: 3) {
            reach("AddNewKeyboard").tap()
            reach("com.davidshi.literacy").tap()      // the app's row in the third-party list adds its keyboard
        }
        reach(keyboardID).tap()
        let fullAccess = settings.switches["Allow Full Access"]
        XCTAssertTrue(fullAccess.waitForExistence(timeout: 10), "the keyboard's page has Allow Full Access")
        if fullAccess.value as? String != "1" {
            // iOS 27 nests the real toggle (the unlabelled switch at the right end) inside the labelled row switch.
            fullAccess.switches.element(boundBy: fullAccess.switches.count - 1).tap()
            // The confirmation is an alert on older iOS and a sheet or dialog on iOS 27: match its button by role.
            let allow = settings.buttons.matching(identifier: "Allow").firstMatch
            tapWhenShown(allow, "iOS asks to confirm Full Access", timeout: 10)
        }
        let on = NSPredicate(format: "value == '1'")
        wait(for: [expectation(for: on, evaluatedWith: fullAccess)], timeout: 10)
        settings.terminate()
    }
}
