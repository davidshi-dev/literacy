import UIKit
import XCTest

/// The delete flows split from `CaptureBehaviourFlowsUITests` so no class nears the 600 s group deadline: a swipe to
/// delete, deleting a sentence or a passage, and 25 deletes in a row. Same stand-ins, same rules: each test seeds or
/// draws what it needs.
@MainActor
final class CaptureDeleteFlowsUITests: CaptureFlowTestCase {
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

    /// Story 12: a sentence is deleted from a word's detail after a confirmation (cancelling keeps it); it leaves the
    /// screen at once, the count drops, and the word stays in To Learn though it has no sighting left.
    func test16_aSentenceIsDeletedFromTheDetailAndTheWordStays() throws {
        executionTimeAllowance = 120
        let (app, word) = openSeededWord(seed: "3")
        let label = word.label
        word.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        let menu = app.buttons["Sentence actions"].firstMatch
        scrollClearOfBars(app, menu, named: "the sentence menu")
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "a sighting of the user's own has a delete")
        let passage = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'passage '")).firstMatch
        XCTAssertTrue(passage.exists)
        XCTAssertTrue(app.staticTexts["Seen 1×"].exists)
        tapSentenceAction(app, "Delete sentence")
        tapWhenShown(app.buttons["Cancel"], "it asks first", timeout: 5)
        XCTAssertTrue(disappears(app.buttons["Cancel"]))
        XCTAssertTrue(passage.exists, "cancelling keeps the sentence")
        tapSentenceAction(app, "Delete sentence")
        tapWhenShown(app.buttons["Delete"], timeout: 5)
        XCTAssertTrue(disappears(passage), "the sentence leaves the screen at once")
        XCTAssertTrue(app.staticTexts["Seen 0×"].waitForExistence(timeout: 5), "and the count drops")
        XCTAssertFalse(menu.exists)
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

    /// 25 words deleted one after another from their detail, as one flow of 25:
    /// nothing crashes and each leaves at once. The count is checked every ten deletes and at the end, not after each:
    /// a query between steps only slows the run. Each round waits
    /// only when an element is not yet showing (`waitForExistence` idles about a second even when it is there).
    func test10_deletesInARow() throws { try deleteInARow(25) }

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
            let back = app.buttons["BackButton"]   // the detail is open; the list may still be settling after the last delete
            XCTAssertTrue(back.exists || back.waitForExistence(timeout: 10), "the detail opened (\(deleted))")
            tapWordAction(app, "Delete word")
            tapWhenShown(app.buttons["Delete"], "the delete asks (\(deleted))", timeout: 10)
            if deleted % 10 == 0 || deleted == count {
                XCTAssertTrue(waitForCount(app, start - deleted), "delete \(deleted) left the detail and the count fell")
            }
        }
        XCTAssertEqual(app.state, .runningForeground, "the app is still running")
    }
}
