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
        XCTAssertEqual(any(app, "breakdown-none-水").label, "水, No breakdown known", "with a note that no breakdown is known")
        any(app, "breakdown-part-氵").tap()
        XCTAssertTrue(app.staticTexts["part-word-测试1"].waitForExistence(timeout: 5), "words with 氵 are listed")
    }

    /// A repeated character (谢谢) shows its breakdown twice.
    func test04_aRepeatedCharacterShowsTwice() throws {
        executionTimeAllowance = 150
        // No small particle (的): Vision drops it on some runs, and the button label is the recognized text.
        let passage = "谢谢朋友"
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

    /// "All parts" lists the ranked parts with meanings and examples; the parts of the user's words are marked.
    func test12_allPartsListsTheCommonPartsAndMarksTheUsersOwn() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "3"])
        try openDetail(app, of: "测试1")
        tapWhenShown(app.buttons["breakdown-all-parts"], "the link sits under the breakdown", timeout: 5)
        XCTAssertTrue(any(app, "parts-list").waitForExistence(timeout: 5), "the list opens")
        let water = any(app, "part-row-氵")
        XCTAssertTrue(water.waitForExistence(timeout: 5), "氵 is among the common parts")
        XCTAssertTrue(water.label.contains("water"), "with its meaning: \(water.label)")
        XCTAssertTrue(water.label.hasSuffix("In your words"), "and marked, as 测 holds it: \(water.label)")
        XCTAssertTrue(any(app, "part-row-氵").label.contains("number "), "with its rank")
    }

    /// Looks: the All parts list at the largest text size, audited.
    func test12b_allPartsAtTheLargestTextSize() throws {
        executionTimeAllowance = 150
        let app = launch(capture: nil, extra: ["-uitest-seed", "3", "-UIPreferredContentSizeCategoryName",
                                               "UICTContentSizeCategoryAccessibilityXXXL"])
        try openDetail(app, of: "测试1")
        scrollClearOfBars(app, app.buttons["breakdown-all-parts"], named: "All parts")
        app.buttons["breakdown-all-parts"].tap()
        XCTAssertTrue(any(app, "part-row-氵").waitForExistence(timeout: 5), "the list opens")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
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

    // MARK: Story 2: the line and the hook

    private func openDetailWithHook(_ mode: String, extra: [String] = []) throws -> XCUIApplication {
        let app = launch(capture: nil, extra: ["-uitest-seed", "3", "-uitest-hook", mode] + extra)
        try openDetail(app, of: "测试1")
        scrollClearOfBars(app, any(app, "hook-show-测"), named: "Show memory hook")
        any(app, "hook-show-测").tap()
        return app
    }

    /// The line shows with the breakdown while the model is still writing; then the hook, kept; a new hook asks again;
    /// an edit is kept and a blank one can't be saved.
    func test06_theLineShowsFirstThenTheHookAndItCanBeEditedAndRenewed() throws {
        executionTimeAllowance = 150
        let release = "/tmp/literacy-hook-release-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: release) }
        let app = try openDetailWithHook("passing", extra: ["-uitest-hook-hold", release])
        XCTAssertTrue(any(app, "breakdown-测").waitForExistence(timeout: 5), "the breakdown shows")
        let line = any(app, "breakdown-line-测")
        XCTAssertTrue(line.exists, "with its line")
        XCTAssertTrue(line.label.hasPrefix("In short: 氵 water"), "the line is from the parts: \(line.label)")
        XCTAssertTrue(any(app, "hook-writing-测").exists, "the hook is still being written, and nothing waited for it")
        XCTAssertTrue(FileManager.default.createFile(atPath: release, contents: Data()), "the model is let go")
        let hook = any(app, "hook-text-测")
        XCTAssertTrue(hook.waitForExistence(timeout: 10), "the hook arrives")
        XCTAssertTrue(hook.label.hasPrefix("Hook for 测: 氵 is water"), hook.label)
        any(app, "hook-edit-测").tap()
        let field = app.textFields["hook-field-测"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "editing shows a field")
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)).tap()   // the cursor at the end
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: ((field.value as? String) ?? "").count + 2))
        let save = app.buttons["hook-save-测"]
        XCTAssertTrue(any(app, "hook-save-why-测").waitForExistence(timeout: 3), "the field is empty, so it says why: \(field.value ?? "nil")")
        XCTAssertFalse(save.isEnabled, "an empty hook can't be saved")
        XCTAssertTrue(any(app, "hook-save-why-测").exists, "and it says why")
        field.typeText("Water on the left, a rule on the right.")
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(hook.waitForExistence(timeout: 5))
        XCTAssertEqual(hook.label, "Hook for 测: Water on the left, a rule on the right.", "the edit is shown")
        any(app, "hook-new-测").tap()
        XCTAssertTrue(app.alerts.buttons["Keep mine"].waitForExistence(timeout: 5), "replacing the user's own hook asks first")
        app.alerts.buttons["Keep mine"].tap()
        XCTAssertEqual(hook.label, "Hook for 测: Water on the left, a rule on the right.", "Keep mine keeps it")
        any(app, "hook-new-测").tap()
        app.alerts.buttons["Replace"].firstMatch.tap()
        let renewed = any(app, "hook-text-测")
        XCTAssertTrue(renewed.waitForExistence(timeout: 10))
        XCTAssertTrue(renewed.label.hasPrefix("Hook for 测: 氵 is water"), "a new hook replaced the edit: \(renewed.label)")
    }

    /// A hook that fails its check twice, a refusal and a missing model each offer "Write your own"; the line stays.
    func test07_aHookThatCannotBeTrustedOffersWriteYourOwn() throws {
        executionTimeAllowance = 200
        for mode in ["failcheck", "refused", "unavailable"] {
            let app = try openDetailWithHook(mode)
            XCTAssertTrue(any(app, "breakdown-line-测").waitForExistence(timeout: 5), "\(mode): the line shows")
            let own = app.buttons["hook-own-测"]
            XCTAssertTrue(own.waitForExistence(timeout: 10), "\(mode): Write your own is offered")
            XCTAssertFalse(any(app, "hook-text-测").exists, "\(mode): no hook is shown")
            own.tap()
            let field = app.textFields["hook-field-测"]
            field.tap()
            field.typeText("my hook")
            app.buttons["hook-save-测"].tap()
            XCTAssertTrue(any(app, "hook-text-测").waitForExistence(timeout: 5), "\(mode): the user's hook is shown")
            app.terminate()
        }
    }

    /// The line and the hook at the largest text size, audited.
    func test08_theHookAtTheLargestTextSize() throws {
        executionTimeAllowance = 150
        let app = try openDetailWithHook("passing", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        // At this size the hook is below the fold (the List builds rows lazily).
        scrollClearOfBars(app, any(app, "hook-new-测"), named: "the new-hook button")
        XCTAssertTrue(any(app, "hook-text-测").waitForExistence(timeout: 10), "the hook shows")
        XCTAssertTrue(any(app, "hook-new-测").exists)
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
    }

    /// A model that doesn't answer in time: the breakdown and line show, then "Write your own", not a spinner for ever.
    func test09_aHookThatTakesTooLongOffersWriteYourOwn() throws {
        executionTimeAllowance = 120
        let app = try openDetailWithHook("passing", extra: ["-uitest-hook-delay", "20000"])
        XCTAssertTrue(any(app, "breakdown-line-测").waitForExistence(timeout: 5), "the line shows")
        XCTAssertTrue(any(app, "hook-writing-测").exists, "the hook is being written")
        XCTAssertTrue(app.buttons["hook-own-测"].waitForExistence(timeout: 15), "after the bound, Write your own is offered")
        XCTAssertFalse(any(app, "hook-writing-测").exists)
    }

    /// Continue sits where it first showed while the breakdown loads and while the hook arrives (#130): the user taps it
    /// without it moving.
    func test10_continueDoesNotMoveWhenTheBreakdownAndHookArrive() throws {
        executionTimeAllowance = 120
        let release = "/tmp/literacy-hook-release-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: release) }
        let app = launch(capture: nil, extra: ["-uitest-seed", "3", "-uitest-hook", "passing", "-uitest-hook-hold", release])
        openPractice(app)
        start(app)
        tapWhenShown(app.buttons["practice-reveal"], "the first card is a read card", timeout: 10)
        app.buttons["practice-knew"].tap()
        let field = app.textFields["practice-reading-field"]
        tapWhenShown(field, "a write card follows", timeout: 5)
        field.typeText("zzz")
        app.buttons["practice-check"].tap()
        let next = app.buttons["practice-continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 5), "the wrong answer shows Continue")
        let first = next.frame
        XCTAssertTrue(any(app, "breakdown-测").waitForExistence(timeout: 3), "the breakdown loaded")
        XCTAssertTrue(any(app, "hook-writing-测").exists, "the hook is still pending")
        XCTAssertEqual(next.frame, first, "Continue did not move when the breakdown loaded")
        XCTAssertTrue(FileManager.default.createFile(atPath: release, contents: Data()), "the model is let go")
        XCTAssertTrue(any(app, "hook-text-测").waitForExistence(timeout: 10), "the hook arrives")
        XCTAssertEqual(next.frame, first, "Continue did not move when the hook arrived")
    }

    /// Word detail (#130): Delete word stays put from the first frame to after the breakdown loads, and the hook opens
    /// on a tap, not before.
    func test11_deleteWordDoesNotMoveAndTheHookOpensOnATap() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "3", "-uitest-hook", "passing"])
        try openDetail(app, of: "测试1")
        let delete = app.buttons["Delete word"]
        scrollClearOfBars(app, delete, named: "Delete word")   // below the fold: the List builds rows lazily
        let first = delete.frame
        XCTAssertTrue(any(app, "breakdown-测").waitForExistence(timeout: 3), "the breakdown is in place")
        XCTAssertEqual(delete.frame, first, "Delete word did not move when the breakdown loaded")
        let show = app.buttons["hook-show-测"]
        XCTAssertTrue(show.exists, "the hook waits for a tap")
        XCTAssertFalse(any(app, "hook-writing-测").exists || any(app, "hook-text-测").exists, "no hook is written unasked")
        show.tap()
        XCTAssertTrue(any(app, "hook-text-测").waitForExistence(timeout: 10), "the tap shows the hook")
    }
}
