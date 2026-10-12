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

    /// SC-025, FR-030: taps on q, p and delete as close to the edge as the system delivers them (8 pt in; the
    /// system keeps touches within about 5 pt of a screen edge for itself) are entered every time.
    func testEdgeKeysAreEnteredEveryTime() {
        let width = app.frame.width
        // The rows' heights, before anything is typed (the bar then shows the letters too).
        let top = text("q").frame.midY
        let bottom = text("m").frame.midY
        func tap(x: CGFloat, y: CGFloat) {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)).tap()
        }
        for _ in 0..<25 { tap(x: 8, y: top) }
        for _ in 0..<25 { tap(x: width - 8, y: top) }
        waitFor(id("typed-line"), "typed")
        let typed = id("typed-line").label
        XCTAssertEqual(typed.filter { $0 == "q" }.count, 25, "every tap near the left edge was entered: \(typed)")
        XCTAssertEqual(typed.filter { $0 == "p" }.count, 25, "every tap near the right edge was entered: \(typed)")
        for _ in 0..<50 { tap(x: width - 8, y: bottom) }
        XCTAssertFalse(id("typed-line").exists, "every delete tap near the right edge was entered")
    }

    /// SC-026, FR-055: the preview bubble is the same height on the top row as on the others.
    func testThePreviewBubbleIsTheSameSizeOnEveryRow() {
        var heights: [String: CGFloat] = [:]
        for label in ["q", "g", "z"] {
            let frame = text(label).frame
            let c = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [self] in
                heights[label] = id("key-bubble").frame.height
                if label == "q" { shot("bubble-top-row") }
            }
            c.press(forDuration: 1.2)
        }
        XCTAssertEqual(heights.count, 3, "a bubble showed for each row: \(heights)")
        XCTAssertGreaterThan(heights["q"] ?? 0, 20, "the bubble is big enough to read: \(heights)")
        XCTAssertEqual(Set(heights.values).count, 1, "one bubble height on every row: \(heights)")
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
        // A word of the dictionary (single characters are left out of a longer input, FR-041); 你好 is among
        // the candidates for "nihaoma" whatever was chosen before.
        let cell = text("你好")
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

    func testHoldingSpaceWithLettersTypedClearsThem() {
        typeLetters("friend")
        waitFor(id("typed-line"), "typed as pinyin")
        text("space").press(forDuration: 0.9)
        waitFor(text("Search: type in your language"), "search is open")
        XCTAssertFalse(id("typed-line").exists, "the typed letters were cleared, so the query is empty")
        XCTAssertEqual(fieldText, "", "and nothing was inserted")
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

    /// SC-024: the heights the app is told for the keyboard are the system keyboard's own sequence on a launch
    /// (iOS 27 reports the bottom bar's height first, then the keyboard's), and a single height every time the
    /// keyboard comes up again.
    func testTheKeyboardHeightsMatchTheSystemKeyboards() {
        func heights(_ when: String) -> String { id("host-keyboard-heights").label }
        // The system keyboard's sequence on a launch, in the same host.
        app.terminate()
        app.launchArguments = ["-keyboard-test-host", "-system-keyboard"]
        app.launch()
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        field.tap()
        // The system keyboard isn't in the app's element tree; the host's own report says it came up.
        for _ in 0..<40 where heights("system").isEmpty { Thread.sleep(forTimeInterval: 0.25) }
        Thread.sleep(forTimeInterval: 1.5)
        let system = heights("system")
        XCTAssertFalse(system.isEmpty)
        // Ours, on launches.
        for launch in 1...3 {
            app.terminate()
            app.launchArguments = ["-keyboard-test-host"]
            app.launch()
            XCTAssertTrue(field.waitForExistence(timeout: 15))
            field.tap()
            XCTAssertTrue(text(hint).waitForExistence(timeout: 10), "the keyboard appears after relaunch \(launch)")
            Thread.sleep(forTimeInterval: 1.5)
            XCTAssertEqual(heights("ours"), system, "the app is told what the system keyboard reports (launch \(launch))")
        }
        // Coming up again in the same session: one height.
        let final = String(heights("ours").split(separator: ",").last ?? "")
        for round in 1...6 {
            app.buttons["host-dismiss"].tap()
            Thread.sleep(forTimeInterval: 0.6)
            field.tap()
            XCTAssertTrue(text(hint).waitForExistence(timeout: 10), "the keyboard appears (round \(round))")
            Thread.sleep(forTimeInterval: 1.0)
            XCTAssertEqual(heights("ours"), final, "one height on appearance \(round)")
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
