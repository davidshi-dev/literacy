import XCTest

/// What the practice flows share: opening practice from the main screen and starting a session.
@MainActor
class PracticeFlowTestCase: CaptureFlowTestCase {
    func openPractice(_ app: XCUIApplication) {
        let button = app.buttons["practice-button"]
        XCTAssertTrue(button.waitForExistence(timeout: 15), "the practice button is on the main screen")
        button.tap()
    }

    func start(_ app: XCUIApplication) {
        let start = app.buttons["practice-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10), "practice offers to start")
        start.tap()
    }
}
