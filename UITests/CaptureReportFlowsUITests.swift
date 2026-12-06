import UIKit
import XCTest

/// The report flows split from `CaptureBehaviourFlowsUITests` so no class nears the 600 s group deadline: word reports
/// from the detail and from the capture's word sheet (one or several words) and the report sheet's accessibility audit.
/// Same stand-ins, same rules: each test seeds or draws what it needs.
@MainActor
final class CaptureReportFlowsUITests: CaptureFlowTestCase {
    /// How many reports in the Reports list read `label`; opens the list and closes it again.
    private func reportsLabelled(_ app: XCUIApplication, _ label: String) -> Int {
        openReports(app)
        XCTAssertTrue(app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'Reports'")).firstMatch
            .waitForExistence(timeout: 10), "the Reports list opened")
        let count = app.staticTexts.matching(NSPredicate(format: "label == %@", label)).count
        app.buttons["Done"].tap()
        return count
    }

    /// A word report filed from a word's detail leaves its sheet and the detail at once, and a word can be deleted right after.
    func test13_aWordReportFromTheDetailThenDelete() throws {
        let (app, word) = openSeededWord(seed: "3")
        let reported = word.label
        word.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        tapSentenceAction(app, "Report a mistake")
        XCTAssertTrue(app.navigationBars["Report word"].waitForExistence(timeout: 5), "the report sheet opens")
        // "Not text" is the default: the word's only sighting goes, so the word does, and the detail leaves with it.
        app.buttons["Save"].tap()
        XCTAssertTrue(disappears(app.buttons[reported]), "the report left the sheet and the detail at once; the word is gone")
        let next = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '测试'")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        let deleted = next.label
        next.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        tapWordAction(app, "Delete word")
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
        tapSentenceAction(app, "Report a mistake")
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
        openReports(app)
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
        openReports(app)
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
        tapSentenceAction(app, "Report a mistake")
        XCTAssertTrue(app.buttons["公园"].waitForExistence(timeout: 5), "the sheet is open")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        try app.performAccessibilityAudit(for: .textClipped)
    }
}
