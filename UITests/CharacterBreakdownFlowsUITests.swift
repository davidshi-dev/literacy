import XCTest

/// Spec 022 Story 1: the breakdown of a word's characters in the word sheet and on a practice card after a wrong answer.
/// The seeded words are 测试1 to 测试3: 测 is 氵 (water) and 则 (hints at the sound), 试 is 讠 and 式.
@MainActor
final class CharacterBreakdownFlowsUITests: PracticeFlowTestCase {
    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

    /// A wrong answer on a practice card shows the word's breakdown; a part lists the other To Learn words with it.
    func test01_aWrongAnswerShowsTheBreakdownAndAPartListsOtherWords() throws {
        executionTimeAllowance = 150
        let app = launch(capture: nil, extra: ["-uitest-seed", "3"])
        openPractice(app)
        start(app)
        tapWhenShown(app.buttons["practice-reveal"], "the first card is a read card", timeout: 10)
        XCTAssertFalse(any(app, "breakdown-测").exists, "a read card shows no breakdown")
        app.buttons["practice-knew"].tap()
        let field = app.textFields["practice-reading-field"]
        tapWhenShown(field, "a write card follows", timeout: 5)
        field.typeText("zzz")
        app.buttons["practice-check"].tap()
        XCTAssertTrue(app.staticTexts["practice-result"].waitForExistence(timeout: 5), "the wrong answer is judged")
        XCTAssertTrue(any(app, "breakdown-测").waitForExistence(timeout: 3), "the breakdown of 测 shows after the wrong answer")
        XCTAssertTrue(any(app, "breakdown-试").exists, "and of 试")
        let part = any(app, "breakdown-part-氵")
        XCTAssertTrue(part.exists, "the part 氵 is shown")
        XCTAssertEqual(part.label, "氵, left, means water", "the part reads its place and meaning")
        XCTAssertEqual(any(app, "breakdown-part-则").label, "则, right, hints at the sound, zé")
        part.tap()
        XCTAssertTrue(any(app, "part-words").waitForExistence(timeout: 5), "tapping a part lists words")
        let others = app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH 'part-word-测试'"))
        XCTAssertTrue(others.firstMatch.waitForExistence(timeout: 5), "other To Learn words with 氵 are listed")
        XCTAssertEqual(others.count, 2, "the word being viewed is not listed")
    }

    /// The word sheet shows a character with no breakdown known as such, and a part with no other word says so.
    func test02_theWordSheetShowsBreakdownsAndNoBreakdownKnown() throws {
        executionTimeAllowance = 150
        let passage = "河水流过小城"
        let app = launch(capture: try fixture(.custom("breakdownsheet", [passage])), extra: ["-uitest-seed", "3"])
        tapWhenShown(app.buttons["EN: " + passage], "the passage is recognized and translated", timeout: 20)
        XCTAssertTrue(app.navigationBars["Words"].waitForExistence(timeout: 5), "the word sheet is showing")
        XCTAssertTrue(any(app, "breakdown-河").waitForExistence(timeout: 5), "河 shows its breakdown")
        XCTAssertTrue(any(app, "breakdown-part-可").exists, "with its part 可")
        XCTAssertTrue(any(app, "breakdown-none-水").exists, "水 is shown alone")
        XCTAssertTrue(app.staticTexts["No breakdown known"].exists, "with a note that no breakdown is known")
        any(app, "breakdown-part-氵").tap()
        XCTAssertTrue(app.staticTexts["part-word-测试1"].waitForExistence(timeout: 5), "words with 氵 are listed")
    }

    /// A repeated character (谢谢) shows its breakdown twice.
    func test04_aRepeatedCharacterShowsTwice() throws {
        executionTimeAllowance = 150
        let passage = "谢谢你的朋友"
        let app = launch(capture: try fixture(.custom("breakdownrepeat", [passage])), extra: ["-uitest-seed", "3"])
        tapWhenShown(app.buttons["EN: " + passage], "the passage is recognized and translated", timeout: 20)
        XCTAssertTrue(app.navigationBars["Words"].waitForExistence(timeout: 5), "the word sheet is showing")
        XCTAssertTrue(any(app, "breakdown-谢").waitForExistence(timeout: 5), "谢 shows its breakdown")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "breakdown-谢").count, 2, "both 谢 of 谢谢 show")
    }

    /// Word detail in To Learn shows the breakdown too.
    func test05_theToLearnDetailShowsTheBreakdown() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "3"])
        try openDetail(app, of: "测试1")
        XCTAssertTrue(any(app, "breakdown-测").waitForExistence(timeout: 5), "the detail shows the breakdown of 测")
        XCTAssertTrue(any(app, "breakdown-part-氵").exists, "with its parts")
    }

    /// Looks: the breakdown on a card at the largest text size.
    func test03_accessibilityAtTheLargestTextSize() throws {
        executionTimeAllowance = 150
        let app = launch(capture: nil, extra: ["-uitest-seed", "3", "-UIPreferredContentSizeCategoryName",
                                               "UICTContentSizeCategoryAccessibilityXXXL"])
        openPractice(app)
        start(app)
        tapWhenShown(app.buttons["practice-reveal"], "the first card is a read card", timeout: 10)
        app.buttons["practice-knew"].tap()
        let field = app.textFields["practice-reading-field"]
        tapWhenShown(field, "a write card follows", timeout: 5)
        field.typeText("zzz")
        app.buttons["practice-check"].tap()
        XCTAssertTrue(any(app, "breakdown-测").waitForExistence(timeout: 5), "the breakdown shows after the wrong answer")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
    }
}
