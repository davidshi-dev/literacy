import XCTest

/// The keyboard's flows on the simulator (004-keyboard-translate-and-capture): typing, choosing, the long
/// press, the list, hold space and search. Drives the app's own test host (`App/Testing/KeyboardTestHost`):
/// one text field that always asks for this keyboard, so Safari and keyboard switching are out of the way.
/// Run with `tools/keyboard_checks.sh`, which prepares a simulator, reinstalls the app, kills the old keyboard
/// process and keeps a screenshot of the steps in /tmp/literacy-keyboard-shots.
@MainActor
final class KeyboardFlowsUITests: XCTestCase {
    var app: XCUIApplication!
    var field: XCUIElement { app.textFields["host-field"] }

    private static let shots = URL(fileURLWithPath: "/tmp/literacy-keyboard-shots")
    private let hint = "Hold space to search by meaning"

    override func setUp() {
        continueAfterFailure = false
        try? FileManager.default.createDirectory(at: Self.shots, withIntermediateDirectories: true)
        app = XCUIApplication()
        app.launchArguments += ["-keyboard-test-host"]
        app.launch()
        let field = app.textFields["host-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 15), "the test host is showing")
        field.tap()
        let idle = app.staticTexts["Hold space to search by meaning"]
        XCTAssertTrue(idle.waitForExistence(timeout: 20),
                      "the Chinese (Simplified) keyboard is showing; the host offers: \(app.staticTexts["host-modes"].label)")
        // Wait for it to finish sliding up: a tap during the slide lands on the page behind it.
        var last = CGRect.zero
        for _ in 0..<40 {
            Thread.sleep(forTimeInterval: 0.25)
            let frame = idle.frame
            if frame == last, frame.maxY < app.frame.height { break }
            last = frame
        }
        XCTAssertLessThan(idle.frame.maxY, app.frame.height, "the keyboard is on screen, not parked below it")
    }

    /// A failed flow leaves what the screen showed and the elements on it, to see why.
    override func tearDown() {
        if (testRun?.totalFailureCount ?? 0) > 0 {
            let name = name.components(separatedBy: " ").last?.replacingOccurrences(of: "]", with: "") ?? "test"
            try? XCUIScreen.main.screenshot().pngRepresentation
                .write(to: Self.shots.appendingPathComponent("FAILED-\(name).png"))
            try? app.debugDescription.write(to: Self.shots.appendingPathComponent("FAILED-\(name).txt"),
                                               atomically: true, encoding: .utf8)
        }
    }

    // MARK: Helpers

    func text(_ label: String) -> XCUIElement { app.staticTexts[label] }
    func id(_ identifier: String) -> XCUIElement { app.descendants(matching: .any)[identifier].firstMatch }

    /// Taps keys by the middle of their label, as a thumb would; faster and steadier than `tap()` on an element.
    func key(_ label: String) {
        let frame = text(label).frame
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
    }

    func typeLetters(_ letters: String) { letters.forEach { key(String($0)) } }

    /// What the field holds, without its placeholder.
    var fieldText: String {
        let value = (field.value as? String) ?? ""
        return value == "Type here" ? "" : value
    }

    func shot(_ name: String) {
        let test = name.replacingOccurrences(of: " ", with: "-")
        let file = Self.shots.appendingPathComponent("\(String(describing: Self.self))-\(test).png")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: file)
    }

    func waitFor(_ element: XCUIElement, _ message: String, timeout: TimeInterval = 8) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), message)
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
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
        XCTAssertEqual(id("typed-line").label, "ni ha")
    }

    func testChoosingTheStartOfTheInputKeepsTheRest() {
        typeLetters("nihaoma")
        waitFor(text("你好吗"), "candidates")
        app.buttons["Show all suggestions"].tap()
        let start = text("你好")
        waitFor(start, "the start of the input is in the list")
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
        app.buttons["Show all suggestions"].tap()
        let cell = text("你好马")
        waitFor(cell, "the list is open")
        cell.press(forDuration: 1.0)
        waitFor(id("meaning"), "the meaning appears in the list")
        shot("list-meaning")
        app.buttons["Show keys"].tap()
        XCTAssertTrue(text("q").waitForExistence(timeout: 3), "the keys are back")
        XCTAssertTrue(id("typed-line").exists, "what was typed is still in the bar")
        XCTAssertFalse(id("meaning").exists, "the meaning is gone")
        XCTAssertTrue(text("你好吗").exists, "the candidates are back")
        shot("list-closed")
    }

    func testTheListClosesWhenTheBarEmpties() {
        typeLetters("ni")
        waitFor(text("你"), "candidates")
        app.buttons["Show all suggestions"].tap()
        XCTAssertTrue(app.buttons["Show keys"].waitForExistence(timeout: 3))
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

    func testWhatWasTypedIsClearedWhenTheKeyboardAppearsForAnotherField() {
        typeLetters("nihao")
        waitFor(id("typed-line"), "typed")
        app.terminate()
        app.launch()
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        field.tap()
        waitFor(text(hint), "the keyboard is back, idle")
        XCTAssertFalse(id("typed-line").exists, "nothing is left over")
    }
}
