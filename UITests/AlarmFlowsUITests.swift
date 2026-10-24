import XCTest

/// Alarms (012-alarm-practice, story 1) against the stand-in alarm service (`-uitest-alarm`): setting one, its next
/// ring time, the list refusing changes while a challenge is pending, and a refused permission. Each test launches once.
@MainActor
final class AlarmFlowsUITests: CaptureFlowTestCase {
    func openAlarms(_ app: XCUIApplication) {
        let button = app.buttons["alarm-button"]
        XCTAssertTrue(button.waitForExistence(timeout: 15), "the alarm button is in the bottom bar")
        button.tap()
        XCTAssertTrue(app.navigationBars["Alarms"].waitForExistence(timeout: 5), "the alarm list opened")
    }

    func addAlarm(_ app: XCUIApplication, label: String) {
        let add = app.buttons["alarm-add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5), "the list offers a new alarm")
        add.tap()
        let field = app.textFields["alarm-label"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the edit sheet is open")
        field.tap()
        field.typeText(label)
        app.buttons["alarm-save"].tap()
    }

    /// Story 1: an alarm is set with a label and the list shows when it next rings.
    func test01_anAlarmIsSetAndShowsItsNextRingTime() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-alarm", "on"])
        openAlarms(app)
        XCTAssertFalse(app.otherElements["alarm-permission-notice"].exists, "alarms are allowed")
        addAlarm(app, label: "Gym")
        let next = app.staticTexts["alarm-next-ring"]
        XCTAssertTrue(next.waitForExistence(timeout: 5), "the new alarm is listed")
        XCTAssertTrue(next.label.hasPrefix("Rings "), "it says when it next rings, not \(next.label)")
        XCTAssertTrue(app.staticTexts["Gym, Once"].exists, "with its label and repeat")
        XCTAssertTrue(app.switches["alarm-toggle"].isEnabled, "a quiet alarm can be turned off")
        app.switches["alarm-toggle"].tap()
        XCTAssertTrue(app.staticTexts["Off"].waitForExistence(timeout: 5), "an alarm turned off has no next ring")
        app.cells.firstMatch.swipeLeft(velocity: .slow)   // slowly, so the action is shown and not run
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "a swipe offers Delete")
        delete.tap()
        let asks = app.staticTexts["Delete this alarm?"]   // the confirmation is a popover: tapping outside it cancels
        let outside = app.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.2))
        XCTAssertTrue(asks.waitForExistence(timeout: 5), "Delete asks first")
        outside.tap()
        XCTAssertTrue(app.staticTexts["Gym, Once"].waitForExistence(timeout: 5), "Cancel keeps the alarm")
        app.buttons["alarm-row"].tap()   // the edit sheet asks too
        XCTAssertTrue(app.textFields["alarm-label"].waitForExistence(timeout: 5), "the edit sheet opened")
        app.swipeUp()   // Delete alarm is below the wheel and the repeat days
        XCTAssertTrue(app.buttons["alarm-delete"].waitForExistence(timeout: 5), "the edit sheet offers Delete alarm")
        app.buttons["alarm-delete"].tap()
        XCTAssertTrue(asks.waitForExistence(timeout: 5), "Delete alarm asks first")
        outside.tap()
        XCTAssertTrue(app.buttons["alarm-delete"].exists, "Cancel keeps the edit sheet and the alarm")
        app.buttons["Cancel"].tap()
        app.cells.firstMatch.swipeLeft(velocity: .slow)
        XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 5), "the swipe offers Delete again")
        app.buttons["Delete"].tap()
        XCTAssertTrue(asks.waitForExistence(timeout: 5), "Delete asks again")
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["No alarms"].waitForExistence(timeout: 5), "an alarm that is not pending can be deleted by a swipe")
    }

    /// Edge case: alarms are not allowed, so the list says so, offers the setting, and the alarm is still listed.
    func test02_aRefusedPermissionIsSaidAndOffersTheSetting() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-alarm", "refused"])
        openAlarms(app)
        addAlarm(app, label: "Gym")
        XCTAssertTrue(app.staticTexts["Alarms can't ring"].waitForExistence(timeout: 5), "the list says alarms can't ring")
        XCTAssertTrue(app.buttons["alarm-open-settings"].exists, "and offers the setting")
        XCTAssertTrue(app.staticTexts["alarm-next-ring"].exists, "the alarm is kept")
    }

    /// Story 1: while a ringing alarm's challenge is pending it cannot be turned off, edited or deleted, and says why.
    func test03_aPendingAlarmIsLockedAndSaysWhy() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-alarm", "ring", "-UIPreferredContentSizeCategoryName",
                                               "UICTContentSizeCategoryAccessibilityXXXL"])
        openAlarms(app)
        let reason = app.staticTexts["alarm-locked-reason"]
        XCTAssertTrue(reason.waitForExistence(timeout: 10), "the ringing alarm says why it is locked")
        XCTAssertEqual(reason.label, "This alarm keeps ringing until you answer its cards.")
        XCTAssertFalse(app.switches["alarm-toggle"].isEnabled, "it cannot be turned off")
        XCTAssertFalse(app.buttons["alarm-row"].isEnabled, "it cannot be edited")
        app.cells.firstMatch.swipeLeft(velocity: .slow)
        XCTAssertFalse(app.buttons["Delete"].waitForExistence(timeout: 2), "a swipe offers no Delete")
        XCTAssertTrue(app.buttons["alarm-row"].exists, "and the alarm is still there")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
    }
}
