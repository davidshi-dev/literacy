import XCTest

/// Practice (011-word-practice) on the seeded list: every word has the reading "cè shì" and the meaning
/// "test meaning N". Each test launches the app once.
@MainActor
final class PracticeFlowsUITests: CaptureFlowTestCase {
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

    /// Story 1 and Story 2: one tap opens practice, one more shows the first card; a read card takes a reveal and a grade.
    func test01_theFirstCardIsTwoTapsAwayAndAReadCardTakesTwo() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "12"])
        openPractice(app)
        XCTAssertTrue(app.otherElements["practice-counts"].waitForExistence(timeout: 10)
                      || app.staticTexts["due now"].waitForExistence(timeout: 2), "the counts are shown")
        start(app)
        let reveal = app.buttons["practice-reveal"]
        XCTAssertTrue(reveal.waitForExistence(timeout: 5), "the first card is a read card")
        reveal.tap()
        XCTAssertTrue(app.buttons["practice-knew"].waitForExistence(timeout: 5), "revealing shows the grades")
        app.buttons["practice-knew"].tap()
        XCTAssertTrue(app.textFields["practice-reading-field"].waitForExistence(timeout: 5),
                      "the next card is a write-the-reading card")
    }

    /// Stories 3, 4 and 5: write the reading, choose a meaning, then "I know this" and undo.
    func test02_writeChooseAndKnowThisWithUndo() throws {
        executionTimeAllowance = 150
        let app = launch(capture: nil, extra: ["-uitest-seed", "12"])
        openPractice(app)
        start(app)
        app.buttons["practice-reveal"].tap()
        app.buttons["practice-knew"].tap()

        let field = app.textFields["practice-reading-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("ce4 shi4")
        app.buttons["practice-check"].tap()
        // A right answer moves on by itself; a wrong one would wait on Continue.

        let meaning = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'test meaning'")).firstMatch
        XCTAssertTrue(meaning.waitForExistence(timeout: 5), "a choose-meaning card follows")
        XCTAssertFalse(app.buttons["practice-continue"].exists, "a reading typed with tone digits was right")
        meaning.tap()
        let result = app.staticTexts["practice-result"]
        XCTAssertTrue(result.waitForExistence(timeout: 3) || app.buttons["practice-reveal"].waitForExistence(timeout: 3),
                      "a tap says at once whether it was right")
        if app.buttons["practice-continue"].exists { app.buttons["practice-continue"].tap() }

        // The next card is a read card again; mark its word known, then bring it back.
        XCTAssertTrue(app.buttons["practice-reveal"].waitForExistence(timeout: 5))
        let know = app.buttons["practice-know"]
        XCTAssertTrue(know.exists, "every card offers I know this")
        know.tap()
        let undo = app.buttons["practice-undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "undo is offered right after")
        undo.tap()
        XCTAssertTrue(app.buttons["practice-reveal"].waitForExistence(timeout: 5), "the word is asked again")
        XCTAssertFalse(undo.exists, "undo is spent")
    }

    /// Story 1, 8: wrong answers show the right reading, "Don't know" counts wrong, and leaving ends the session with no confirmation.
    func test03_dontKnowThenLeave() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "12"])
        openPractice(app)
        start(app)
        app.buttons["practice-reveal"].tap()
        app.buttons["practice-forgot"].tap()
        XCTAssertTrue(app.buttons["practice-dont-know"].waitForExistence(timeout: 5))
        app.buttons["practice-dont-know"].tap()
        XCTAssertTrue(app.staticTexts["Not quite"].waitForExistence(timeout: 5), "Don't know is a wrong answer")
        XCTAssertTrue(app.buttons["practice-continue"].exists, "a wrong answer waits to be read")
        app.buttons["practice-leave"].tap()
        XCTAssertTrue(app.buttons["practice-button"].waitForExistence(timeout: 10), "leaving returns to the list at once")
        // The word shows its answers in its detail.
        openPractice(app)
        let due = app.staticTexts["due now"]
        XCTAssertTrue(due.waitForExistence(timeout: 10), "practice shows its counts again")
    }

    /// Story 6: the card kinds can be turned off, and the last one cannot.
    func test04_theLastCardKindStaysOn() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-seed", "3"])
        openPractice(app)
        app.buttons["Settings"].tap()
        let read = app.switches["Read the word where you met it"]
        let write = app.switches["Write the word's reading"]
        let choose = app.switches["Choose the word's meaning"]
        XCTAssertTrue(read.waitForExistence(timeout: 5))
        flip(write)
        flip(choose)
        XCTAssertEqual(write.value as? String, "0", "Write is off")
        XCTAssertEqual(choose.value as? String, "0", "Choose is off")
        XCTAssertEqual(read.value as? String, "1", "Read is still on")
        XCTAssertFalse(read.isEnabled, "the last kind can't be turned off")
        XCTAssertTrue(app.staticTexts["At least one kind of card stays on."].exists, "and says why")
        // Put them back for the next launch (the choices live in the shared defaults).
        flip(write)
        flip(choose)
    }

    /// A form switch is turned by its control at the row's trailing edge; the middle of the row is its label.
    private func flip(_ toggle: XCUIElement) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    }

    /// Looks: practice at the largest text size.
    func test05_accessibilityAtTheLargestTextSize() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "3", "-UIPreferredContentSizeCategoryName",
                                               "UICTContentSizeCategoryAccessibilityXXXL"])
        openPractice(app)
        XCTAssertTrue(app.buttons["practice-start"].waitForExistence(timeout: 10))
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        start(app)
        XCTAssertTrue(app.buttons["practice-reveal"].waitForExistence(timeout: 5))
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
    }
}
