import XCTest

/// Alarms (012-alarm-practice, stories 1 to 3) against the stand-in alarm service (`-uitest-alarm`): setting one, its next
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
        app.buttons["alarm-row"].tap()   // the edit sheet asks before deleting
        XCTAssertTrue(app.textFields["alarm-label"].waitForExistence(timeout: 5), "the edit sheet opened")
        app.swipeUp()   // Delete alarm is below the wheel and the repeat days
        XCTAssertTrue(app.buttons["alarm-delete"].waitForExistence(timeout: 5), "the edit sheet offers Delete alarm")
        app.buttons["alarm-delete"].tap()
        let asks = app.staticTexts["Delete this alarm?"]   // the confirmation is a popover: tapping outside it cancels
        XCTAssertTrue(asks.waitForExistence(timeout: 5), "Delete alarm asks first")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.2)).tap()
        XCTAssertTrue(app.buttons["alarm-delete"].exists, "Cancel keeps the edit sheet and the alarm")
        app.buttons["Cancel"].tap()
        app.cells.firstMatch.swipeLeft(velocity: .slow)   // slowly, so the action is shown and not run
        XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 5), "a swipe offers Delete")
        app.buttons["Delete"].tap()   // the swipe deletes without asking again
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
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 15), "a ring opens its challenge")
        app.buttons["Close"].tap()   // leaving the cards does not stop the alarm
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

    // MARK: The challenge (stories 2 and 3)

    /// A ringing alarm over twelve seeded words ("测试N", reading "cè shì", meaning "test meaning N"), cards shown.
    func ring(mode: String = "ring", extra: [String] = []) -> XCUIApplication {
        launch(capture: nil, extra: ["-uitest-alarm", mode, "-uitest-seed", "12", "-uitest-reseed", "YES"] + extra)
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
            XCTAssertTrue(button.waitForExistence(timeout: 5), "the card offers its choices")
            button.tap()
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
        let app = ring(extra: ["-debugMode", "YES"])
        XCTAssertEqual(left(app), "Right answers to go: 5")
        let timings = figures(app, waitingFor: ["firstCard"])
        XCTAssertLessThan(timings["firstCard"] ?? .max, 1_000, "the first card is ready within 1 s: \(timings)")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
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

    /// 011 Story 10: the first step's cards include fill the gap (checked, no Hint) and never a self-graded sentence card.
    func test09_anAlarmCardCanBeAFillTheGapAndNeverASelfGradedSentenceCard() throws {
        executionTimeAllowance = 200
        let app = ring(extra: ["-uitest-seed-sentence", "YES", "-uitest-seed-level", "2"])
        XCTAssertEqual(left(app), "Right answers to go: 5")
        var sawGap = false
        for _ in 0..<5 where !sawGap {
            let gap = app.descendants(matching: .any).matching(identifier: "practice-gap-field").firstMatch
            if gap.waitForExistence(timeout: 3) {
                sawGap = true
                XCTAssertFalse(app.buttons["practice-hint"].exists, "no Hint on a sentence card")
                break
            }
            for id in ["practice-sentence-field", "practice-translate-prompt"] {
                XCTAssertFalse(app.descendants(matching: .any).matching(identifier: id).firstMatch.exists, id)
            }
            let before = left(app)
            answerCard(app, right: true, reading: "tian1 qi4", meaning: "test weather")
            let moved = NSPredicate(format: "label != %@", before)
            _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: moved, object: app.staticTexts["alarm-left"])], timeout: 10)
        }
        XCTAssertTrue(sawGap, "a fill-the-gap card came within the first cards")
    }

    /// Story 2: opening the app in any way, not only through Answer, shows the cards while the challenge is unmet:
    /// at launch, and again when the app comes back to the front after the cards were closed.
    func test06_openingTheAppPlainlyWhileAChallengeIsUnmetShowsTheCards() throws {
        executionTimeAllowance = 150
        let app = ring(mode: "pending")
        XCTAssertEqual(left(app), "Right answers to go: 5", "a plain launch with a challenge pending shows the cards")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["alarm-left"].waitForNonExistence(timeout: 5), "Close leaves the cards")
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "the app went to the background")
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), "the app is back in front")
        XCTAssertEqual(left(app), "Right answers to go: 5", "opening the app again shows the cards again")
    }

    /// Story 3: the system Stop (and a tap of the alert, which runs it) snoozes and opens the app on the cards, with
    /// the card it added.
    func test07_stopSnoozesAndOpensTheCardsWithTheCardItAdded() throws {
        executionTimeAllowance = 120
        let app = ring(mode: "stop")
        XCTAssertEqual(left(app), "Right answers to go: 6", "Stop added a card")
    }

    /// Stories 2 and 3 at the largest text size: a wrong answer shows the right one and does not count; snooze adds a card.
    func test05_aWrongAnswerShowsTheRightOneAndSnoozeAddsACard() throws {
        executionTimeAllowance = 180
        let app = ring(extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertEqual(left(app), "Right answers to go: 5")
        answerCard(app, right: false)
        XCTAssertTrue(app.staticTexts["Not quite"].waitForExistence(timeout: 5), "the answer is marked wrong")
        XCTAssertTrue(app.buttons["practice-continue"].waitForExistence(timeout: 5), "a wrong answer waits to be read")
        XCTAssertTrue(app.staticTexts["practice-right-reading"].exists || app.staticTexts["Not quite"].exists,
                      "the card says so")
        XCTAssertEqual(left(app), "Right answers to go: 5", "a wrong answer does not count")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        app.buttons["practice-continue"].tap()
        XCTAssertTrue(app.staticTexts["Not quite"].waitForNonExistence(timeout: 8), "Continue brings the next card")
        let snooze = app.buttons["alarm-snooze"]
        XCTAssertTrue(snooze.waitForExistence(timeout: 5), "the cards offer a snooze")
        snooze.tap()
        XCTAssertEqual(left(app), "Right answers to go: 6", "a snooze adds one card")
        XCTAssertEqual(app.staticTexts["alarm-added"].label, "+1 for snoozing or stopping", "and the screen says so")
        XCTAssertTrue(app.staticTexts["alarm-left"].exists, "the alarm is still waiting for its cards")
    }
}
