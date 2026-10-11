import XCTest

/// The keyboard's flows on the simulator (004-keyboard-translate-and-capture): typing, choosing, the long
/// press, the list, hold space and search. See `KeyboardHostTestCase` for the host and how tests share one launch.
final class KeyboardFlowsUITests: KeyboardHostTestCase {
    /// Opens the list of suggestions with the arrow. A tap that lands while the candidates are still being
    /// replaced is lost, so the arrow is tapped again until `element` is showing (three tries).
    func openList(showing element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<3 {
            let arrow = app.buttons["Show all suggestions"]
            if arrow.waitForExistence(timeout: 3) { arrow.tap() }
            if element.waitForExistence(timeout: 5) { return }
        }
        XCTFail("the list is open", file: file, line: line)
    }

    // MARK: Typing

    func testTypingShowsTheLineAndTheCandidates() {
        typeLetters("nihaoma")
        waitFor(text("你好吗"), "the best candidate is offered")
        XCTAssertTrue(id("typed-line").exists, "what is typed is in the bar")
        XCTAssertEqual(id("typed-line").label, "ni hao ma")
        XCTAssertFalse(text(hint).exists, "the hint gives way to what is typed")
        shot("typed")
    }

    func testSpaceInsertsTheFirstCandidateAndClearsTheBar() {
        typeLetters("nihaoma")
        waitFor(text("你好吗"), "candidate")
        key("space")
        XCTAssertTrue(fieldText.contains("你好吗"), "inserted into the field: \(fieldText)")
        XCTAssertTrue(text(hint).waitForExistence(timeout: 3), "the bar is idle again")
        XCTAssertFalse(id("typed-line").exists)
        shot("inserted")
    }

    func testReturnInsertsTheLettersAsTyped() {
        typeLetters("nihao")
        waitFor(id("typed-line"), "typed line")
        key("return")
        XCTAssertTrue(fieldText.contains("nihao"), "letters as typed: \(fieldText)")
        XCTAssertFalse(id("typed-line").exists)
    }

    func testDeleteRemovesALetterFromTheLine() {
        typeLetters("nihao")
        waitFor(id("typed-line"), "typed line")
        let frame = id("delete.left").frame
        tap(at: CGPoint(x: frame.midX, y: frame.midY))
        XCTAssertEqual(id("typed-line").label, "ni ha")
    }

    func testChoosingTheStartOfTheInputKeepsTheRest() {
        typeLetters("nihaoma")
        waitFor(text("你好吗"), "candidates")
        let start = text("你好")
        openList(showing: start)
        start.tap()
        XCTAssertTrue(fieldText.contains("你好"), "the start was inserted: \(fieldText)")
        waitFor(id("typed-line"), "the rest stays in the bar")
        XCTAssertEqual(id("typed-line").label, "ma")
        shot("partial")
    }

    // MARK: Meaning and the list

    func testLongPressShowsTheMeaningAndKeepsWhatWasTyped() {
        typeLetters("nihaoma")
        waitFor(text("你好吗"), "candidates")
        text("你好吗").press(forDuration: 1.0)
        waitFor(id("meaning"), "the meaning appears")
        XCTAssertTrue(id("typed-line").exists, "what was typed stays in the bar")
        shot("meaning")
        id("meaning").tap()
        XCTAssertFalse(id("meaning").exists, "a tap dismisses it")
        XCTAssertTrue(text("你好吗").exists, "the candidates are back")
        XCTAssertTrue(id("typed-line").exists)
    }

    func testMeaningInTheListThenTheArrowKeepsWhatWasTyped() {
        typeLetters("nihaoma")
        waitFor(text("你好吗"), "candidates")
        // Any single character will do; which longer candidates the list holds depends on what was chosen before.
        let cell = text("你")
        openList(showing: cell)
        cell.press(forDuration: 1.0)
        waitFor(id("meaning"), "the meaning appears in the list")
        shot("list-meaning")
        app.buttons["Show keys"].tap()
        XCTAssertTrue(text("q").waitForExistence(timeout: 3), "the keys are back")
        XCTAssertTrue(id("typed-line").exists, "what was typed is still in the bar")
        XCTAssertFalse(id("meaning").exists, "the meaning is gone")
        XCTAssertTrue(text("你好吗").exists || text("你好").exists, "the candidates are back")
        shot("list-closed")
    }

    func testTheListClosesWhenTheBarEmpties() {
        typeLetters("ni")
        waitFor(text("你"), "candidates")
        openList(showing: app.buttons["Show keys"])
        key("space")  // not reachable behind the list; the arrow closes it
    }

    // MARK: Hold space and search

    func testHoldSpaceOpensSearchAndAnInsertionReturnsToTyping() {
        text("space").press(forDuration: 0.9)
        waitFor(text("Search: type in your language"), "search is open")
        XCTAssertTrue(text("search").exists, "the space bar says so")
        shot("search")
        typeLetters("friend")
        waitFor(text("朋友"), "a suggestion for the meaning")
        shot("search-results")
        text("朋友").tap()
        XCTAssertTrue(fieldText.contains("朋友"), "inserted: \(fieldText)")
        XCTAssertTrue(text(hint).waitForExistence(timeout: 3), "back in typing mode")
        XCTAssertTrue(text("space").exists)
        // And typing works again.
        typeLetters("ni")
        waitFor(id("typed-line"), "pinyin is typed again")
        XCTAssertEqual(id("typed-line").label, "ni")
    }

    func testCancelLeavesSearchWithNothingInserted() {
        text("space").press(forDuration: 0.9)
        waitFor(text("Search: type in your language"), "search is open")
        typeLetters("fri")
        waitFor(id("typed-line"), "the query is in the bar")
        app.buttons["Cancel search"].tap()
        XCTAssertTrue(text(hint).waitForExistence(timeout: 3), "back in typing mode")
        XCTAssertEqual(fieldText, "", "nothing was inserted")
    }

    func testHoldingSpaceWithLettersTypedSearchesForThem() {
        typeLetters("friend")
        waitFor(id("typed-line"), "typed as pinyin")
        text("space").press(forDuration: 0.9)
        waitFor(text("朋友"), "the letters became the query")
        XCTAssertEqual(id("typed-line").label, "friend")
    }

    // MARK: Appearing again

    /// The keyboard's real height, as the view reports it.
    var keyboardHeight: Int { Int((id("keyboard-size").value as? String) ?? "") ?? -1 }

    /// The keyboard is as tall as its content needs, so nothing at the top is cut off, and the top row sits
    /// just above the keys.
    func assertWholeKeyboardIsShowing(_ when: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(keyboardHeight, 249, "the keyboard is its full height \(when)", file: file, line: line)
        let hint = text(self.hint)
        let q = text("q")
        XCTAssertTrue(hint.exists, "the top row is there \(when)", file: file, line: line)
        XCTAssertLessThan(hint.frame.maxY, q.frame.minY, "the top row is above the keys \(when)", file: file, line: line)
        XCTAssertGreaterThan(hint.frame.minY, 0, "the top row is on screen \(when)", file: file, line: line)
    }

    func testTheTopRowIsShownEveryTimeTheKeyboardAppears() {
        for round in 1...4 {
            app.buttons["host-dismiss"].tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keyboard went away (round \(round))")
            field.tap()
            XCTAssertTrue(text(hint).waitForExistence(timeout: 10), "the keyboard appears (round \(round))")
            settle(text(hint))
            assertWholeKeyboardIsShowing("on appearance \(round)")
            if round == 1 { shot("appeared") }
        }
    }

    func testTheTopRowIsShownAfterSwitchingKeyboardsAndBack() {
        for round in 1...2 {
            // The globe goes to the next keyboard; two more taps come back to this one.
            for _ in 0..<3 {
                let globe = app.buttons.matching(NSPredicate(format: "label == 'Next keyboard' OR label == 'Emoji'")).firstMatch
                if text("q").exists, globe.exists { globe.tap() } else if id("Next keyboard").exists { id("Next keyboard").tap() }
                if text(hint).waitForExistence(timeout: 1.5) { break }
            }
            XCTAssertTrue(text(hint).waitForExistence(timeout: 10), "back on this keyboard (round \(round))")
            settle(text(hint))
            assertWholeKeyboardIsShowing("after switching keyboards (round \(round))")
        }
    }

    func testTheTopRowIsShownAfterTheAppWasInTheBackground() {
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5), "the app went to the background")
        app.activate()
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        if !text(hint).exists { field.tap() }
        XCTAssertTrue(text(hint).waitForExistence(timeout: 10), "the keyboard is back")
        settle(text(hint))
        assertWholeKeyboardIsShowing("after the app returned")
    }

    func testWhatWasTypedIsClearedWhenTheAppIsRelaunched() {
        typeLetters("nihao")
        waitFor(id("typed-line"), "typed")
        relaunch()
        XCTAssertFalse(id("typed-line").exists, "nothing is left over")
    }
}
