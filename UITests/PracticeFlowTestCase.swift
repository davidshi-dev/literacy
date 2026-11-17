import XCTest

/// What the practice flows share: opening practice from the main screen and starting a session.
@MainActor
class PracticeFlowTestCase: CaptureFlowTestCase {
    func openPractice(_ app: XCUIApplication) {
        let button = app.buttons["practice-button"]
        tapWhenShown(button, "the practice button is on the main screen", timeout: 15)
    }

    func start(_ app: XCUIApplication) {
        let start = app.buttons["practice-start"]
        tapWhenShown(start, "practice offers to start", timeout: 10)
    }
}
