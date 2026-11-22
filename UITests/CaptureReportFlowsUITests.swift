import UIKit
import XCTest

/// The report and delete flows split from `CaptureBehaviourFlowsUITests` so neither class nears the 600 s group
/// deadline: a swipe to delete, word reports from the detail and from the capture's word sheet, deleting a sentence or
/// a passage, and fifty deletes in a row. Same stand-ins, same rules: each test seeds or draws what it needs.
@MainActor
final class CaptureReportFlowsUITests: CaptureFlowTestCase {
    /// How many reports in the Reports list read `label`; opens the list and closes it again.
    private func reportsLabelled(_ app: XCUIApplication, _ label: String) -> Int {
        openMore(app, "Reports")
        XCTAssertTrue(app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'Reports'")).firstMatch
            .waitForExistence(timeout: 10), "the Reports list opened")
        let count = app.staticTexts.matching(NSPredicate(format: "label == %@", label)).count
        app.buttons["Done"].tap()
        return count
    }

    /// Whether `element` is gone within 5 s. (The list's title is not used here: while the search field is active the
    /// bar can show the field instead of the title.)
    private func disappears(_ element: XCUIElement) -> Bool {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            if !element.exists { return true }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return false
    }

    /// Launches with `seed` words and narrows the list to them, which earlier runs on this simulator may have left below others.
    private func openSeededWord(seed: String) -> (app: XCUIApplication, word: XCUIElement) {
        let app = launch(capture: nil, extra: ["-uitest-seed", seed])
        let search = app.searchFields.firstMatch
        tapWhenShown(search, "the list has a search field", timeout: 15)
        search.typeText("测试")
        let word = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '测试'")).firstMatch
        if !word.waitForExistence(timeout: 5) {   // the first keystrokes after a cold launch are sometimes dropped
            search.buttons["Clear text"].tap()
            search.typeText("测试")
        }
        XCTAssertTrue(word.waitForExistence(timeout: 10), "a seeded word is listed")
        return (app, word)
    }

    /// A swipe to delete asks first, and a row whose level no longer matches the filter stays until the filter changes.
    func test12_swipeToDeleteAsksAndAFilteredRowStays() throws {
        let (app, word) = openSeededWord(seed: "5")
        let label = word.label
        word.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'everywhere it was seen'")).firstMatch
            .waitForExistence(timeout: 5), "the swipe asks before deleting")
        // The confirmation is a popover: tapping outside it cancels.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.2)).tap()
        XCTAssertTrue(app.buttons[label].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons[label].exists, "dismissing it keeps the word")
        XCTAssertTrue(app.buttons[label].exists, "and its row")
        app.buttons[label].swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'everywhere it was seen'")).firstMatch
            .waitForExistence(timeout: 5))
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(disappears(app.buttons[label]), "confirming deletes it")

        // Under the Unfamiliar filter, setting a word to Know leaves its row in place.
        app.searchFields.firstMatch.typeText("\n")   // submit: the keyboard goes, the search stays
        app.segmentedControls.buttons["1"].firstMatch.tap()
        let kept = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '测试'")).firstMatch
        XCTAssertTrue(kept.waitForExistence(timeout: 5))
        let keptLabel = kept.label.components(separatedBy: ",").first ?? ""
        kept.swipeRight()
        app.buttons["Know"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", keptLabel + ",")).firstMatch
            .waitForExistence(timeout: 5), "the row stays under the filter")
    }

    /// A word report filed from a word's detail leaves its sheet and the detail at once, and a word can be deleted right after.
    func test13_aWordReportFromTheDetailThenDelete() throws {
        let (app, word) = openSeededWord(seed: "3")
        let reported = word.label
        word.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        let report = app.buttons["Report a mistake"]
        scrollClearOfBars(app, report, named: "the report button, below the characters")
        tapWhenShown(report, "the detail has a report button", timeout: 10)
        XCTAssertTrue(app.navigationBars["Report word"].waitForExistence(timeout: 5), "the report sheet opens")
        // "Not text" is the default: the word's only sighting goes, so the word does, and the detail leaves with it.
        app.buttons["Save"].tap()
        XCTAssertTrue(disappears(app.buttons[reported]), "the report left the sheet and the detail at once; the word is gone")
        let next = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '测试'")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        let deleted = next.label
        next.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        scrollClearOfBars(app, app.buttons["Delete word"], named: "Delete word")
        app.buttons["Delete word"].tap()
        app.buttons["Delete"].tap()
        XCTAssertTrue(disappears(app.buttons[deleted]), "a word can be deleted right after a report")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// Story 2 (#80): a report from a word's detail starts with that word picked and the sentence's other word off;
    /// Save waits for a pick; Not text with both picked removes the sighting from both words, and Reports shows one report.
    func test18_aWordReportFromTheDetailPicksSeveralWords() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed-sentence", "PAIR"])
        let word = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '天气'")).firstMatch
        XCTAssertTrue(word.waitForExistence(timeout: 15), "the seeded word is listed")
        let filedBefore = reportsLabelled(app, "Not text: 天气, 公园")   // reports outlive a launch
        word.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        let report = app.buttons["Report a mistake"]
        tapWhenShown(report, timeout: 10)
        XCTAssertTrue(app.navigationBars["Report word"].waitForExistence(timeout: 5))
        let opening = app.buttons["天气"], other = app.buttons["公园"]
        XCTAssertTrue(opening.waitForExistence(timeout: 5) && other.exists, "the sentence's words are chips")
        XCTAssertTrue(opening.isSelected, "the word the report was opened from starts picked")
        XCTAssertFalse(other.isSelected)
        opening.tap()
        XCTAssertFalse(opening.isSelected)
        XCTAssertFalse(app.buttons["Save"].isEnabled, "Save with no word picked is disabled")
        XCTAssertTrue(app.staticTexts["Pick at least one word"].exists, "and says why")
        opening.tap()
        other.tap()
        XCTAssertTrue(opening.isSelected && other.isSelected)
        app.buttons["Save"].tap()   // Not text is the default kind
        XCTAssertTrue(disappears(word), "the sighting left both words, so the list is empty")
        XCTAssertTrue(disappears(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '公园'")).firstMatch))
        openMore(app, "Reports")
        XCTAssertTrue(app.staticTexts["Not text: 天气, 公园"].waitForExistence(timeout: 10), "the report names both words")
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == 'Not text: 天气, 公园'")).count, filedBefore + 1,
                       "one report, not one per word")
    }

    /// Story 2 (#80): the same from a capture's word sheet, where nothing has filed a word report before: the tapped
    /// word starts picked, a second is picked, Wrong reading or meaning with a note changes nothing in To Learn.
    func test19_aWordReportFromTheCaptureWordSheetPicksSeveralWords() throws {
        executionTimeAllowance = 150
        let screen = CaptureFixture.custom("report-pick", ["蓝牙键盘连接说明"])
        let app = launch(capture: try fixture(screen))
        let note = "both off \(UUID().uuidString.prefix(6))"   // reports outlive a launch: this one is told apart by its note
        let label = "Reading/meaning: 蓝牙, 键盘 — \(note)"
        let passage = app.buttons["EN: 蓝牙键盘连接说明"]
        XCTAssertTrue(passage.waitForExistence(timeout: 20))
        XCTAssertTrue(summary(app).waitForExistence(timeout: 10), "collected")
        passage.tap()
        XCTAssertTrue(app.navigationBars["Words"].waitForExistence(timeout: 5), "the word sheet opened")
        let row = app.staticTexts["蓝牙"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        swipeRowLeft(row)
        // The row's action, not the screen's Report button: the one beside the row.
        let reports = app.buttons.matching(NSPredicate(format: "label == 'Report'"))
        XCTAssertTrue(reports.firstMatch.waitForExistence(timeout: 5), "a word row offers Report")
        let action = reports.allElementsBoundByIndex.first { abs($0.frame.midY - row.frame.midY) < row.frame.height }
        XCTAssertNotNil(action, "and it is on the row")
        action?.tap()
        XCTAssertTrue(app.navigationBars["Report word"].waitForExistence(timeout: 5))
        let tapped = app.buttons["蓝牙"], second = app.buttons["键盘"]
        XCTAssertTrue(tapped.waitForExistence(timeout: 5) && second.exists)
        XCTAssertTrue(tapped.isSelected, "the tapped word starts picked")
        XCTAssertFalse(second.isSelected)
        second.tap()
        let meaning = app.descendants(matching: .any)["Wrong reading or meaning"].firstMatch
        scrollClearOfBars(app, meaning, named: "the kinds of mistake")   // below the picture and the chips
        tapWhenShown(meaning, "the kinds of mistake are listed", timeout: 5)
        let field = app.textFields["Optional"]
        tapWhenShown(field, timeout: 5)
        field.typeText(note)
        app.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Words"].waitForExistence(timeout: 10), "back on the word sheet")
        app.buttons["Done"].tap()
        app.buttons["Close"].tap()
        let before = listCount(app)
        XCTAssertGreaterThan(before, 1, "To Learn still holds the passage's words")
        openMore(app, "Reports")
        XCTAssertTrue(app.staticTexts[label].waitForExistence(timeout: 10), "the report names both words")
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", label)).count, 1,
                       "one report, not one per word")
    }

    /// Story 2 (#80): the report sheet passes the accessibility audit at the largest text size, its chips wrapping.
    func test20_theReportSheetPassesTheAuditAtTheLargestTextSize() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed-sentence", "PAIR", "-UIPreferredContentSizeCategoryName",
                                               "UICTContentSizeCategoryAccessibilityXXXL"])
        let word = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '天气'")).firstMatch
        // The Learned link above the rows can fill the screen at this size: scroll, bounded, until the row exists.
        for _ in 0..<6 where !word.waitForExistence(timeout: 3) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(word.exists, "the 天气 row is in the list")
        // A row at this size is as tall as the space between the bars: scroll its title clear, and tap that.
        let title = word.staticTexts["天气"]
        scrollClearOfBars(app, title, named: "the 天气 title")
        title.tap()
        let report = app.buttons["Report a mistake"]
        scrollClearOfBars(app, report, named: "the report button, below the characters")
        tapWhenShown(report, timeout: 10)
        XCTAssertTrue(app.buttons["公园"].waitForExistence(timeout: 5), "the sheet is open")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        try app.performAccessibilityAudit(for: .textClipped)
    }

    /// Story 12: a sentence is deleted from a word's detail after a confirmation (cancelling keeps it); it leaves the
    /// screen at once, the count drops, and the word stays in To Learn though it has no sighting left.
    func test16_aSentenceIsDeletedFromTheDetailAndTheWordStays() throws {
        executionTimeAllowance = 120
        let (app, word) = openSeededWord(seed: "3")
        let label = word.label
        word.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        let delete = app.buttons["Delete sentence"]
        scrollClearOfBars(app, delete, named: "Delete sentence")
        XCTAssertTrue(delete.waitForExistence(timeout: 10), "a sighting of the user's own has a delete")
        let passage = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'passage '")).firstMatch
        XCTAssertTrue(passage.exists)
        XCTAssertTrue(app.staticTexts["Seen 1×"].exists)
        delete.tap()
        tapWhenShown(app.buttons["Cancel"], "it asks first", timeout: 5)
        XCTAssertTrue(disappears(app.buttons["Cancel"]))
        XCTAssertTrue(passage.exists, "cancelling keeps the sentence")
        delete.tap()
        tapWhenShown(app.buttons["Delete"], timeout: 5)
        XCTAssertTrue(disappears(passage), "the sentence leaves the screen at once")
        XCTAssertTrue(app.staticTexts["Seen 0×"].waitForExistence(timeout: 5), "and the count drops")
        XCTAssertFalse(delete.exists)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label.components(separatedBy: ",").first ?? label))
            .firstMatch.waitForExistence(timeout: 5), "the word stays in To Learn with no sighting")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// Story 12: a passage deleted on the capture screen after a confirmation (cancelling keeps it): its box leaves the
    /// picture, the other box stays, and the shared word stays in To Learn with one sighting fewer.
    func test17_aPassageIsDeletedFromTheCaptureScreenAndItsWordsStay() throws {
        executionTimeAllowance = 120
        let screen = CaptureFixture.custom("delete-passage", ["系统偏好设定", "系统输入法"])
        let app = launch(capture: try fixture(screen))
        let passage = app.buttons["EN: 系统偏好设定"]
        XCTAssertTrue(passage.waitForExistence(timeout: 20))
        XCTAssertTrue(summary(app).waitForExistence(timeout: 10), "collected")
        passage.tap()
        let delete = app.buttons["Delete passage"]
        tapWhenShown(delete, "collection is done: the delete is on", timeout: 5)
        tapWhenShown(app.buttons["Cancel"], "it asks first", timeout: 5)
        XCTAssertTrue(disappears(app.buttons["Cancel"]))
        XCTAssertTrue(delete.exists, "cancelling keeps the sheet and the passage")
        delete.tap()
        let confirm = app.buttons["Delete"]
        tapWhenShown(confirm, timeout: 5)
        XCTAssertTrue(disappears(passage), "its box leaves the picture")
        XCTAssertTrue(app.buttons["EN: 系统输入法"].exists, "the other box stays")
        app.buttons["Close"].tap()
        try openDetail(app, of: "系统")
        scrollClearOfBars(app, app.staticTexts["Seen 1×"], named: "the Seen header")
        XCTAssertTrue(app.staticTexts["Seen 1×"].exists, "the word stays with one sighting fewer")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// 50 words deleted one after another from their detail, as two flows of 25 so each stays well under the cap:
    /// nothing crashes and each leaves at once. The count is checked every ten deletes and at the end, not after each:
    /// a query between steps only slows the run. Each round scrolls only when "Delete word" is off screen, and waits
    /// only when an element is not yet showing (`waitForExistence` idles about a second even when it is there).
    func test10a_deletesInARow_first25() throws { try deleteInARow(25) }
    func test10b_deletesInARow_second25() throws { try deleteInARow(25) }

    private func deleteInARow(_ count: Int) throws {
        executionTimeAllowance = 220
        let app = launch(capture: nil, extra: ["-uitest-seed", "60"])
        let start = listCount(app)
        XCTAssertGreaterThanOrEqual(start, 60)
        app.buttons["Sort"].tap()
        app.buttons["Newest"].tap()   // the seeded words are the newest; the default order lists older words first
        for deleted in 1...count {
            let word = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '测试'")).firstMatch
            XCTAssertTrue(word.exists || word.waitForExistence(timeout: 10), "a seeded word is listed (\(deleted))")
            word.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
            let delete = app.buttons["Delete word"]
            let back = app.buttons["BackButton"]   // the detail is open; its lazy rows below the characters may not exist yet
            XCTAssertTrue(back.exists || back.waitForExistence(timeout: 10), "the detail opened (\(deleted))")
            // The last character's hook settles the layout: "Writing a hook" turns into a longer text and moves Delete word.
            let settled = app.buttons["hook-new-试"]
            XCTAssertTrue(settled.exists || settled.waitForExistence(timeout: 10), "the characters' hooks are written (\(deleted))")
            // Always: a row under the tab bar reports itself hittable, so existence says nothing about a tap landing.
            scrollClearOfBars(app, delete, named: "Delete word (\(deleted))")
            delete.tap()
            let confirm = app.buttons["Delete"]
            XCTAssertTrue(confirm.exists || confirm.waitForExistence(timeout: 10), "the delete asks (\(deleted))")
            confirm.tap()
            if deleted % 10 == 0 || deleted == count {
                XCTAssertTrue(waitForCount(app, start - deleted), "delete \(deleted) left the detail and the count fell")
            }
        }
        XCTAssertEqual(app.state, .runningForeground, "the app is still running")
    }
}
