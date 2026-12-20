import XCTest

/// Alarms (012-alarm-practice, stories 1 to 3) against the stand-in alarm service (`-uitest-alarm`): setting one, its next
/// ring time, the list refusing changes while a challenge is pending, and a refused permission. Each test launches once.
@MainActor
final class AlarmFlowsUITests: CaptureFlowTestCase {
    /// What every audit here checks: labels, hit regions and clipped text.
    static let audited: XCUIAccessibilityAuditType = [.sufficientElementDescription, .hitRegion, .textClipped]

    func openAlarms(_ app: XCUIApplication) {
        open(tab: "alarm-button", title: "Alarms", in: app, timeout: 15)
    }

    func addAlarm(_ app: XCUIApplication, label: String) {
        let add = app.buttons["alarm-add"]
        tapWhenShown(add, "the list offers a new alarm", timeout: 5)
        let field = app.textFields["alarm-label"]
        tapWhenShown(field, "the edit sheet is open", timeout: 5)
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
        try app.performAccessibilityAudit(for: Self.audited)   // the list at the default size; test03 audits it at XXXL
        XCTAssertTrue(app.switches["alarm-toggle"].isEnabled, "a quiet alarm can be turned off")
        app.switches["alarm-toggle"].tap()
        XCTAssertTrue(app.staticTexts["Off"].waitForExistence(timeout: 5), "an alarm turned off has no next ring")
        app.buttons["alarm-row"].tap()   // the edit sheet asks before deleting
        XCTAssertTrue(app.textFields["alarm-label"].waitForExistence(timeout: 5), "the edit sheet opened")
        try app.performAccessibilityAudit(for: Self.audited)
        app.swipeUp()   // Delete alarm is below the wheel and the repeat days
        tapWhenShown(app.buttons["alarm-delete"], "the edit sheet offers Delete alarm", timeout: 5)
        let asks = app.staticTexts["Delete this alarm?"]   // the confirmation is a popover: tapping outside it cancels
        XCTAssertTrue(asks.waitForExistence(timeout: 5), "Delete alarm asks first")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.2)).tap()
        XCTAssertTrue(app.buttons["alarm-delete"].exists, "Cancel keeps the edit sheet and the alarm")
        app.buttons["Cancel"].tap()
        app.cells.firstMatch.swipeLeft(velocity: .slow)   // slowly, so the action is shown and not run
        tapWhenShown(app.buttons["Delete"], "a swipe offers Delete", timeout: 5)   // the swipe deletes without asking again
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

    /// Story 1: an alarm the system refuses to set is listed as not set, with a way to try again, which sets it.
    func test02b_aRefusedAlarmIsListedAsNotSetAndTryAgainSetsIt() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-alarm", "failing"])
        openAlarms(app)
        addAlarm(app, label: "Gym")
        let next = app.staticTexts["alarm-next-ring"]
        XCTAssertTrue(next.waitForExistence(timeout: 5), "the alarm is listed")
        XCTAssertEqual(next.label, "Couldn't set this alarm", "a refused alarm says it is not set")
        let retry = app.buttons["alarm-retry"]
        XCTAssertTrue(retry.exists, "and offers Try again")
        retry.tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: retry)
        waitForExpectations(timeout: 5)   // bounded: Try again goes away once the alarm is set
        XCTAssertTrue(next.label.hasPrefix("Rings "), "it now says when it rings, not \(next.label)")
    }

    /// Story 1: while a ringing alarm's challenge is pending it cannot be turned off, edited or deleted, and says why.
    func test03_aPendingAlarmIsLockedAndSaysWhy() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-alarm", "ring", "-UIPreferredContentSizeCategoryName",
                                               "UICTContentSizeCategoryAccessibilityXXXL"])
        tapWhenShown(app.buttons["Close"], "a ring opens its challenge", timeout: 15)   // leaving the cards does not stop the alarm
        openAlarms(app)
        let reason = app.staticTexts["alarm-locked-reason"]
        XCTAssertTrue(reason.waitForExistence(timeout: 10), "the ringing alarm says why it is locked")
        XCTAssertEqual(reason.label, "This alarm keeps ringing until you answer its cards.")
        XCTAssertFalse(app.switches["alarm-toggle"].isEnabled, "it cannot be turned off")
        XCTAssertFalse(app.buttons["alarm-row"].isEnabled, "it cannot be edited")
        app.cells.firstMatch.swipeLeft(velocity: .slow)
        XCTAssertFalse(app.buttons["Delete"].waitForExistence(timeout: 2), "a swipe offers no Delete")
        XCTAssertTrue(app.buttons["alarm-row"].exists, "and the alarm is still there")
        try app.performAccessibilityAudit(for: Self.audited)
    }

    // MARK: The challenge (stories 2 and 3)

    /// A ringing alarm over twelve seeded words ("测试N", reading "cè shì", meaning "test meaning N"), cards shown.
    func ring(mode: String = "ring", extra: [String] = []) -> XCUIApplication {
        launch(capture: nil, extra: ["-uitest-alarm", mode, "-uitest-seed", "12"] + extra)
    }

    func left(_ app: XCUIApplication) -> String {
        let count = app.staticTexts["alarm-left"]
        XCTAssertTrue(count.waitForExistence(timeout: 15), "the challenge says how many answers are left")
        return count.label
    }

    /// Answers the card on screen. A right answer moves on by itself after 0.7 s, so only the count shows it (the
    /// caller waits for that); a wrong one stays marked with its Continue button.
    /// `reading` and `meaning` are the right answers of a seeded list word; by default the ones of "测试 N".
    func answerCard(_ app: XCUIApplication, right: Bool, reading: String = "ce shi", meaning rightMeaning: String? = nil) {
        let field = app.textFields["practice-reading-field"]
        let word = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "测试")).firstMatch
        XCTAssertTrue(rightMeaning != nil || field.waitForExistence(timeout: 10) || word.waitForExistence(timeout: 10), "a card is shown")
        if field.exists {
            field.tap()
            field.typeText((right ? reading : "zzz") + "\n")
        } else {
            let meaning = rightMeaning ?? "test meaning " + word.label.dropFirst(2)
            let wrong = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'test meaning ' AND label != %@", meaning)).firstMatch
            let button = right ? app.buttons[meaning] : wrong
            tapWhenShown(button, "the card offers its choices", timeout: 5)
        }
    }

    /// Waits for the count to read `expected`, once a right answer has moved the challenge on.
    func waitForLeft(_ app: XCUIApplication, _ expected: Int) {
        let count = app.staticTexts["Right answers to go: \(expected)"]
        XCTAssertTrue(count.waitForExistence(timeout: 10), "\(expected) right answers are left, not \(left(app))")
    }

    /// Story 2: a ring opens the cards (the first within a second), 5 right answers stop the alarm and unlock it.
    func test04_fiveRightAnswersStopTheAlarmAndUnlockIt() throws {
        executionTimeAllowance = 240
        let app = ring(extra: ["-uitest-probes"])
        XCTAssertEqual(left(app), "Right answers to go: 5")
        let timings = figures(app, waitingFor: ["firstCard"])
        XCTAssertLessThan(timings["firstCard"] ?? .max, 1_000, "the first card is ready within 1 s: \(timings)")
        try app.performAccessibilityAudit(for: Self.audited)
        for expected in [4, 3, 2, 1] {
            answerCard(app, right: true)
            waitForLeft(app, expected)
        }
        answerCard(app, right: true)
        XCTAssertTrue(app.staticTexts["alarm-left"].waitForNonExistence(timeout: 8), "the fifth right answer stops the alarm")
        openAlarms(app)
        XCTAssertTrue(app.switches["alarm-toggle"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["alarm-locked-reason"].exists, "the alarm is unlocked")
        XCTAssertTrue(app.switches["alarm-toggle"].isEnabled, "and can be turned off again")
    }

    /// 011 Story 9 / 012 Story 2: an alarm card offers the hint, and a hinted right answer counts.
    func test08_anAlarmCardOffersTheHintAndAHintedRightAnswerCounts() throws {
        executionTimeAllowance = 150
        let app = ring(extra: ["-uitest-seed-sentence", "YES"])
        XCTAssertEqual(left(app), "Right answers to go: 5")
        let hint = app.buttons["practice-hint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 10), "the alarm's card offers Hint")
        XCTAssertTrue(hint.isEnabled, "天气 has example sentences")
        hint.tap()
        XCTAssertTrue(app.staticTexts["practice-hint-sentence"].waitForExistence(timeout: 5), "the hint shows a sentence")
        answerCard(app, right: true, reading: "tian1 qi4", meaning: "test weather")
        waitForLeft(app, 4)
    }

    /// Story 2: opening the app in any way, not only through Answer, shows the cards while the challenge is unmet:
    /// at launch, and again when the app comes back to the front after the cards were closed.
    func test06_openingTheAppPlainlyWhileAChallengeIsUnmetShowsTheCards() throws {
        executionTimeAllowance = 150
        let app = ring(mode: "pending")
        XCTAssertEqual(left(app), "Right answers to go: 5", "a plain launch with a challenge pending shows the cards")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["alarm-left"].waitForNonExistence(timeout: 5), "Close leaves the cards")
        backgroundAndReturn(app)
        XCTAssertEqual(left(app), "Right answers to go: 5", "opening the app again shows the cards again")
    }

    /// Story 3: the system Stop (and a tap of the alert, which runs it) snoozes without opening the app, and the
    /// tap on the alert (the launch here) opens the cards. Cards are added only when the alarm rings again.
    func test07_stopSnoozesAndTheAlertTapOpensTheCardsWithNoneAdded() throws {
        executionTimeAllowance = 120
        let app = ring(mode: "stop")
        XCTAssertEqual(left(app), "Right answers to go: 5", "Stop adds nothing until the alarm rings again")
    }

    /// Story 3: a held ring that sounded unseen adds 5 cards, and the screen says why.
    func test07b_aRingThatSoundedUnseenAddsCardsAndSaysWhy() throws {
        executionTimeAllowance = 120
        let app = ring(mode: "missed")
        XCTAssertEqual(left(app), "Right answers to go: 10", "the ring that rang again added 5 cards")
        XCTAssertEqual(app.staticTexts["alarm-added"].label, "+5 because the alarm rang again")
    }

    /// Stories 2 and 3 at the largest text size: a wrong answer shows the right one and does not count; snooze adds none.
    func test05_aWrongAnswerShowsTheRightOneAndSnoozeAddsNoCards() throws {
        executionTimeAllowance = 180
        let app = ring(extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertEqual(left(app), "Right answers to go: 5")
        XCTAssertTrue(app.textFields["practice-reading-field"].waitForExistence(timeout: 10), "the reading field is on screen")
        try app.performAccessibilityAudit(for: Self.audited)
        answerCard(app, right: false)
        XCTAssertTrue(app.staticTexts["Not quite"].waitForExistence(timeout: 5), "the answer is marked wrong")
        XCTAssertTrue(app.buttons["practice-continue"].waitForExistence(timeout: 5), "a wrong answer waits to be read")
        XCTAssertEqual(app.staticTexts["practice-right-reading"].label, "cè shì", "and shows the right reading")
        XCTAssertEqual(left(app), "Right answers to go: 5", "a wrong answer does not count")
        try app.performAccessibilityAudit(for: Self.audited)
        app.buttons["practice-continue"].tap()
        XCTAssertTrue(app.staticTexts["Not quite"].waitForNonExistence(timeout: 8), "Continue brings the next card")
        let snooze = app.buttons["alarm-snooze"]
        tapWhenShown(snooze, "the cards offer a snooze", timeout: 5)
        XCTAssertEqual(left(app), "Right answers to go: 5", "a snooze adds no cards until the alarm rings again")
        XCTAssertTrue(app.staticTexts["alarm-left"].exists, "the alarm is still waiting for its cards")
    }

    /// Story 5: an alarm the system does not hold is flagged with a fix, and the fix sets it.
    func test09_anAlarmTheSystemDoesNotHoldIsFlaggedAndTheFixSetsIt() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-alarm", "unregistered", "-UIPreferredContentSizeCategoryName",
                                               "UICTContentSizeCategoryAccessibilityXXXL"])
        openAlarms(app)
        addAlarm(app, label: "Gym")
        let fix = app.buttons["alarm-problem-fix"]
        XCTAssertTrue(fix.waitForExistence(timeout: 5), "the row says the alarm may not ring and offers the fix")
        XCTAssertTrue(app.staticTexts["alarm-problem"].label.hasSuffix("May not ring: the system holds no alarm for it"), "and says why")
        try app.performAccessibilityAudit(for: Self.audited)   // the list with a problem row, at XXXL
        fix.tap()
        XCTAssertTrue(app.staticTexts["alarm-problem"].waitForNonExistence(timeout: 5), "the fix clears the warning")
    }

    /// Story 5: with alarm permission off the row says so and offers the setting.
    func test10_anAlarmPermissionThatIsOffIsFlaggedWithTheSetting() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-alarm", "permission-off"])
        openAlarms(app)
        addAlarm(app, label: "Gym")
        XCTAssertTrue(app.staticTexts["alarm-problem"].waitForExistence(timeout: 5), "the row says why")
        XCTAssertTrue(app.staticTexts["alarm-problem"].label.hasSuffix("May not ring: alarms aren't allowed"))
        XCTAssertTrue(app.staticTexts["alarm-notifications-off"].exists, "and the list says notifications are off")
        XCTAssertTrue(app.buttons["alarm-notifications-open-settings"].exists, "with a way to Settings")
        XCTAssertTrue(app.buttons["alarm-problem-fix"].label.hasPrefix("Open Settings"), "and offers the setting")
    }

    /// Story 5: Test ring rings the alarm 10 s later through the cards, and one right answer ends it.
    func test11_aTestRingIsMetByOneRightAnswer() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-alarm", "on", "-uitest-seed", "12"])
        openAlarms(app)
        addAlarm(app, label: "Gym")
        let row = app.buttons["alarm-row"]
        tapWhenShown(row, "the alarm is listed", timeout: 5)
        app.swipeUp()   // the time wheel pushes the buttons below the fold
        tapWhenShown(app.buttons["alarm-test-ring"], "the edit sheet offers Test ring", timeout: 5)
        XCTAssertTrue(app.staticTexts["alarm-test-ring-note"].waitForExistence(timeout: 5), "the list says a ring is coming")
        XCTAssertTrue(app.staticTexts["Right answers to go: 1"].waitForExistence(timeout: 30), "the test ring opens one card")
        answerCard(app, right: true)
        XCTAssertTrue(app.staticTexts["alarm-left"].waitForNonExistence(timeout: 8), "one right answer ends the test ring")
        XCTAssertFalse(app.staticTexts["alarm-test-ring-note"].exists, "and the note is gone")
    }
}
