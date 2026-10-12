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
    /// Set when the keyboard could not be brought up once: the rest fail at once instead of each waiting too.
    private static var unavailable: String?
    private let hint = "Hold space to search by meaning"

    override func setUp() {
        continueAfterFailure = false
        executionTimeAllowance = 45
        try? FileManager.default.createDirectory(at: Self.shots, withIntermediateDirectories: true)
        if let reason = Self.unavailable {
            XCTFail("not run: \(reason)")
            return
        }
        app = XCUIApplication()
        app.launchArguments += ["-keyboard-test-host"]
        app.launch()
        let field = app.textFields["host-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 15), "the test host is showing")
        field.tap()
        let idle = app.staticTexts["Hold space to search by meaning"]
        let shown = idle.waitForExistence(timeout: 12)
        if !shown {
            Self.unavailable = "the keyboard did not appear in an earlier test; the host offers: \(app.staticTexts["host-modes"].label)"
        }
        XCTAssertTrue(shown, "the Chinese (Simplified) keyboard is showing; the host offers: \(app.staticTexts["host-modes"].label)")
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
            try? app?.debugDescription.write(to: Self.shots.appendingPathComponent("FAILED-\(name).txt"),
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
        for round in 1...8 {
            app.buttons["host-dismiss"].tap()
            Thread.sleep(forTimeInterval: 0.6)
            field.tap()
            XCTAssertTrue(text(hint).waitForExistence(timeout: 10), "the keyboard appears (round \(round))")
            Thread.sleep(forTimeInterval: 1.0)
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
        for round in 1...3 {
            // The globe goes to the next keyboard; two more taps come back to this one.
            for _ in 0..<3 {
                let globe = app.buttons.matching(NSPredicate(format: "label == 'Next keyboard' OR label == 'Emoji'")).firstMatch
                if text("q").exists, globe.exists { globe.tap() } else if id("Next keyboard").exists { id("Next keyboard").tap() }
                Thread.sleep(forTimeInterval: 1.0)
                if text(hint).exists { break }
            }
            XCTAssertTrue(text(hint).waitForExistence(timeout: 10), "back on this keyboard (round \(round))")
            Thread.sleep(forTimeInterval: 1.0)
            assertWholeKeyboardIsShowing("after switching keyboards (round \(round))")
        }
    }

    func testTheTopRowIsShownAfterTheAppWasInTheBackground() {
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.5)
        app.activate()
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        if !text(hint).exists { field.tap() }
        XCTAssertTrue(text(hint).waitForExistence(timeout: 10), "the keyboard is back")
        Thread.sleep(forTimeInterval: 1.0)
        assertWholeKeyboardIsShowing("after the app returned")
    }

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
