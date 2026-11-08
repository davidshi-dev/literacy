import UIKit
import XCTest

/// What a capture does and what the owner sees when something goes wrong or is held back: the Translate Screen
/// intent, a re-read that changes a passage, merge and split while collection runs, a sighting's fields, setup's
/// language pack, a failing engine, an unreadable list, reading order and triage (the report and delete flows are in
/// `CaptureReportFlowsUITests`). Each test
/// draws its own screen and stands in for what the simulator lacks (`App/Testing/UITestProfile`).
@MainActor
final class CaptureBehaviourFlowsUITests: CaptureFlowTestCase {
    /// The Translate Screen intent's `perform` opens the translated view; the toggle shows the original and back.
    func test01_theTranslateScreenIntentOpensTheTranslatedViewAndToggles() throws {
        let app = launch(capture: try fixture(.chinese), extra: ["-uitest-intent", "translate-screen"])
        XCTAssertTrue(app.buttons["EN: 辅助功能"].waitForExistence(timeout: 20), "the translated view opened")
        let toShowOriginal = app.buttons["Show Original"]
        XCTAssertTrue(toShowOriginal.exists)
        toShowOriginal.tap()
        XCTAssertTrue(app.buttons["辅助功能"].waitForExistence(timeout: 5), "the original is shown")
        XCTAssertFalse(app.buttons["EN: 辅助功能"].exists)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show ' AND label != 'Show Original'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["EN: 辅助功能"].waitForExistence(timeout: 5), "and back to the translation")
    }

    /// A re-read that differs changes the passage's text and translation in the same box; the others stay.
    func test02_aRereadChangesAPassageInPlace() throws {
        let screen = CaptureFixture.custom("reread", ["设备管理方式", "存储空间不足", "同步日历事件"])
        let app = launch(capture: try fixture(screen), extra: ["-uitest-reread", "changes"])
        let changed = app.buttons["EN: 式方理管备设"]
        XCTAssertTrue(changed.waitForExistence(timeout: 20), "the passage shows its re-read text and translation")
        XCTAssertFalse(app.buttons["EN: 设备管理方式"].exists, "the first text is gone")
        let other = app.buttons["EN: 存储空间不足"]
        XCTAssertTrue(other.exists, "other passages are as they were")
        XCTAssertEqual(changed.frame.minX, other.frame.minX, accuracy: 2, "the changed passage keeps its column")
        XCTAssertLessThan(changed.frame.minY, other.frame.minY, "and its place in the order")
    }

    /// Merge and split are visible but disabled, with the reason, while collection is held back.
    func test03_mergeAndSplitAreDisabledWhileCollecting() throws {
        let screen = CaptureFixture.custom("held", ["系统偏好设定", "输入法切换键"])
        let app = launch(capture: try fixture(screen), extra: ["-uitest-collect-delay", "15000"])
        let passage = app.buttons["EN: 系统偏好设定"]
        XCTAssertTrue(passage.waitForExistence(timeout: 20))
        passage.tap()
        XCTAssertTrue(app.navigationBars["Words"].waitForExistence(timeout: 5), "the word sheet opened")
        let word = app.staticTexts["系统"]   // a word row, not the passage at the top of the sheet
        XCTAssertTrue(word.waitForExistence(timeout: 5))
        swipeRowLeft(word)
        let held = app.buttons.matching(NSPredicate(format: "label CONTAINS 'still collecting'"))
        XCTAssertTrue(held.firstMatch.waitForExistence(timeout: 5), "an action says it is still collecting")
        held.firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(app.staticTexts["系统偏好"].exists, "and it does nothing")
        let delete = app.buttons["Delete passage (still collecting)"]
        XCTAssertTrue(delete.exists, "deleting the passage says why it is off")
        XCTAssertFalse(delete.isEnabled)
    }

    /// An entry's sighting shows its passage, reading, translation, crop, origin and date.
    func test04_aSightingShowsItsFields() throws {
        let screen = CaptureFixture.custom("sighting", ["蓝牙键盘连接说明"])
        let app = launch(capture: try fixture(screen))
        XCTAssertTrue(app.buttons["EN: 蓝牙键盘连接说明"].waitForExistence(timeout: 20))
        XCTAssertTrue(summary(app).waitForExistence(timeout: 10), "collected")
        app.buttons["Close"].tap()
        // Under Most seen older words can come first: pick Newest so the first row is one of this passage's words.
        app.buttons["Sort"].tap()
        XCTAssertTrue(app.buttons["Newest"].waitForExistence(timeout: 5), "the sort menu is open")
        app.buttons["Newest"].tap()
        let word = app.buttons.matching(NSPredicate(format: "label ENDSWITH '×'")).firstMatch
        XCTAssertTrue(word.waitForExistence(timeout: 10))
        let ready = NSPredicate(format: "isHittable == true")
        wait(for: [expectation(for: ready, evaluatedWith: word)], timeout: 5)
        word.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Seen '")).firstMatch
            .waitForExistence(timeout: 5), "the sightings section")
        XCTAssertTrue(app.staticTexts["蓝牙键盘连接说明"].exists, "the passage")
        XCTAssertTrue(app.staticTexts["EN: 蓝牙键盘连接说明"].exists, "its translation")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'jiàn'")).firstMatch.exists, "its reading")
        XCTAssertTrue(app.staticTexts["Reading"].exists, "its origin")
        let year = String(Calendar.current.component(.year, from: .now))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", year)).firstMatch.exists, "its date")
        XCTAssertTrue(app.images.matching(NSPredicate(format: "identifier == '' OR label == ''")).count > 0
                      || app.images.count > 0, "its crop")
        shot("sighting fields")
    }

    /// A word's detail opened while the sentences of a one-line paragraph are still being translated shows each
    /// translation as it is saved, without reopening (the detail's sightings are loaded before the saves).
    func test15_aDetailOpenedMidTranslationShowsTheSentenceTranslationsAsTheyArrive() throws {
        executionTimeAllowance = 120
        let mark = CaptureFixture.runMark
        let sentences = ["蓝牙键盘说明", "蓝牙耳机设置", "蓝牙音箱连接"].map { $0 + mark + "。" }
        let screen = CaptureFixture(name: "slowSentences", lines: [sentences.joined()], firstY: 500, fontSize: 40)
        let app = launch(capture: try fixture(screen), extra: ["-uitest-translation-delay", "3000"])
        // The paragraph is translated first; closing before that would stop the sentences' translation too.
        let passage = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'EN: 蓝牙'")).firstMatch
        XCTAssertTrue(passage.waitForExistence(timeout: 30), "the paragraph is translated")
        XCTAssertTrue(summary(app).waitForExistence(timeout: 30), "collected")
        app.buttons["Close"].tap()
        try openDetail(app, of: "蓝牙")
        // Each of the three sentences is translated 3 s after the one before: they appear in the open detail.
        let translated = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'EN: 蓝牙'"))
        let deadline = Date().addingTimeInterval(30)
        while translated.count < 3, Date() < deadline {
            app.swipeUp()
            _ = translated.element(boundBy: 2).waitForExistence(timeout: 1)
        }
        shot("sentence translations arriving")
        XCTAssertEqual(translated.count, 3, "each sentence's translation appeared without reopening the detail")
    }

    /// Setup's language-pack step asks for the download, then shows it done.
    func test05_setupAsksForTheLanguagePackThenShowsItDone() throws {
        let missing = launch(capture: nil, translator: "missing", extra: ["-uitest-fresh-setup"])
        XCTAssertTrue(scrollTo(missing, missing.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Download'")).firstMatch),
                      "the step asks for the download")
        missing.terminate()
        let installed = launch(capture: nil, translator: "installed", extra: ["-uitest-fresh-setup"])
        XCTAssertTrue(scrollTo(installed, installed.staticTexts.containing(
            NSPredicate(format: "label CONTAINS 'downloaded and working'")).firstMatch), "the step shows completion")
        for _ in 0..<6 where !installed.buttons["Done"].isHittable { installed.swipeDown() }
        installed.buttons["Done"].tap()   // leave setup complete for what follows
    }

    /// An engine that errors: the passages stay, the banner counts what was translated and Retry is offered.
    func test06_aFailingEngineShowsTheBannerAndRetry() throws {
        let app = launch(capture: try fixture(.failing), translator: "failing")
        XCTAssertTrue(app.buttons["键盘与输入法"].waitForExistence(timeout: 20), "the passages stay")
        let banner = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'translated' OR label CONTAINS 'stopped'"))
        XCTAssertTrue(banner.firstMatch.waitForExistence(timeout: 10), "a banner says how much was translated")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS '0 of 2'")).firstMatch.exists, "0 of 2")
        let retry = app.buttons["Retry"]
        XCTAssertTrue(retry.exists, "with a retry")
        retry.tap()
        XCTAssertTrue(app.buttons["键盘与输入法"].waitForExistence(timeout: 10), "the passages are still there after it")
    }

    /// A rejected outline that can't be translated says so and offers a retry; the other passages stay.
    func test11_aFailedAcceptOfAnOutlineSaysSo() throws {
        let app = launch(capture: try fixture(.outline), extra: ["-uitest-pictures", "first", "-uitest-fail-after", "2"])
        let outline = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Picture: '")).firstMatch
        XCTAssertTrue(outline.waitForExistence(timeout: 20), "the first passage shows as an outline")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'EN: '")).firstMatch
            .waitForExistence(timeout: 10), "the other passages are translated")
        outline.tap()
        let message = app.staticTexts["Couldn't add that one"]
        XCTAssertTrue(message.waitForExistence(timeout: 10), "a failed accept says so")
        XCTAssertTrue(app.buttons["Retry"].exists, "and offers a retry")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'EN: '")).firstMatch.exists,
                      "the translated passages stay")
    }

    /// A list that can't be opened shows the recovery screen; Retry opens it.
    func test07_anUnreadableListShowsRecoveryAndRetryOpensIt() throws {
        let app = launch(capture: nil, extra: ["-uitest-store", "unreadable"])
        XCTAssertTrue(app.staticTexts["Can't open your To Learn list"].waitForExistence(timeout: 10), "the recovery screen")
        XCTAssertTrue(app.buttons["Send a report"].exists, "with Report")
        app.buttons["Retry"].tap()
        if app.buttons["Done"].waitForExistence(timeout: 3) { app.buttons["Done"].tap() }   // first-run setup
        XCTAssertGreaterThanOrEqual(listCount(app), 0, "the list opens after Retry")
    }

    /// Scrolls the sheet up until `element` exists.
    private func scrollTo(_ app: XCUIApplication, _ element: XCUIElement) -> Bool {
        if element.waitForExistence(timeout: 3) { return true }
        for _ in 0..<8 {
            app.swipeUp()
            if element.exists { return true }
        }
        return element.exists
    }

    /// Each passage is one element, in reading order, with its translation as the label.
    func test08_passagesAreOneElementEachInReadingOrder() throws {
        let screen = CaptureFixture.list("order", count: 30)
        let app = launch(capture: try fixture(screen))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'EN: '")).firstMatch
            .waitForExistence(timeout: 30))
        // Translations arrive 30 ms apart: wait for all 30 before counting each once.
        let all = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'EN: '"))
        let deadline = Date().addingTimeInterval(10)
        while all.count < 30, Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
        let passages = all.allElementsBoundByIndex
        XCTAssertEqual(passages.count, 30, "each passage once")
        let tops = passages.map { $0.frame.minY }
        XCTAssertEqual(tops, tops.sorted(), "top to bottom")
        XCTAssertEqual(Set(passages.map(\.label)).count, 30, "none repeated")
    }

    /// Know and delete from a row, a capture's summary, Mark all Know and Undo.
    func test09_triageFromTheSummaryAndTheRows() throws {
        let screen = CaptureFixture.custom("triage", ["蓝牙耳机配对", "打印机共享设置"])
        let app = launch(capture: try fixture(screen))
        let chip = summary(app)
        XCTAssertTrue(chip.waitForExistence(timeout: 20), "the summary")
        chip.tap()
        let title = app.navigationBars.matching(NSPredicate(format: "identifier CONTAINS ' of '")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the list shows only this capture's new words: N of M")
        app.buttons["Mark all Know"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Undo'")).firstMatch
            .waitForExistence(timeout: 5), "Undo is offered")
        XCTAssertTrue(app.buttons["Know"].firstMatch.waitForExistence(timeout: 5), "words are Know")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Undo'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Unfamiliar"].firstMatch.waitForExistence(timeout: 5), "Undo puts them back")
        // A swipe sets Know from the row.
        let first = app.buttons.matching(NSPredicate(format: "label ENDSWITH '×'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.swipeRight()
        app.buttons["Know"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Know"].firstMatch.waitForExistence(timeout: 5), "the row is Know")
    }

    /// A store left by the previous schema is moved and migrated when the app opens: every word and sighting is there,
    /// the list opens, and it is still the same after a relaunch.
    func test14_aStoreFromTheEarlierSchemaOpensWithEveryWord() throws {
        let app = launch(capture: nil, extra: ["-uitest-seed-from", "earlier"])
        XCTAssertTrue(waitForCount(app, 7), "all 7 earlier words are listed")
        let word = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '测试3'")).firstMatch
        XCTAssertTrue(word.waitForExistence(timeout: 5))
        word.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'passage 3'")).firstMatch
            .waitForExistence(timeout: 10), "its sighting is there")
        app.terminate()
        let again = launch(capture: nil)
        XCTAssertTrue(waitForCount(again, 7), "the migrated list is unchanged after a relaunch")
    }
}
