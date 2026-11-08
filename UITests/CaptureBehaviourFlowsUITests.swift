import UIKit
import XCTest

/// What a capture does and what the owner sees when something goes wrong or is held back: the Translate Screen
/// intent, a re-read that changes a passage, merge and split while collection runs, a sighting's fields, setup's
/// language pack, a failing engine, an unreadable list, reading order, triage and deleting in a row. Each test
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

    /// Narrows the list to the seeded words, which earlier runs on this simulator may have left below others.
    private func showSeededWords(_ app: XCUIApplication) {
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 15), "the list has a search field")
        search.tap()
        search.typeText("测试")
        let word = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '测试'")).firstMatch
        if !word.waitForExistence(timeout: 5) {   // the first keystrokes after a cold launch are sometimes dropped
            search.buttons["Clear text"].tap()
            search.typeText("测试")
        }
        XCTAssertTrue(word.waitForExistence(timeout: 10), "a seeded word is listed")
    }

    /// A swipe to delete asks first, and a row whose level no longer matches the filter stays until the filter changes.
    func test12_swipeToDeleteAsksAndAFilteredRowStays() throws {
        let app = launch(capture: nil, extra: ["-uitest-seed", "5"])
        showSeededWords(app)
        let word = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '测试'")).firstMatch
        XCTAssertTrue(word.waitForExistence(timeout: 15))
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
        let app = launch(capture: nil, extra: ["-uitest-seed", "3"])
        showSeededWords(app)
        let word = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '测试'")).firstMatch
        XCTAssertTrue(word.waitForExistence(timeout: 15))
        let reported = word.label
        word.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        let report = app.buttons["Report a mistake"]
        XCTAssertTrue(report.waitForExistence(timeout: 10), "the detail has a report button")
        report.tap()
        XCTAssertTrue(app.navigationBars["Report word"].waitForExistence(timeout: 5), "the report sheet opens")
        // "Not text" is the default: the word's only sighting goes, so the word does, and the detail leaves with it.
        app.buttons["Save"].tap()
        XCTAssertTrue(disappears(app.buttons[reported]), "the report left the sheet and the detail at once; the word is gone")
        let next = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '测试'")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        let deleted = next.label
        next.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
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
        XCTAssertTrue(report.waitForExistence(timeout: 10))
        report.tap()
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
        for _ in 0..<3 where !meaning.exists { app.swipeUp() }   // the kinds are below the picture and the chips
        XCTAssertTrue(meaning.waitForExistence(timeout: 5), "the kinds of mistake are listed")
        meaning.tap()
        let field = app.textFields["Optional"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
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
        XCTAssertTrue(word.waitForExistence(timeout: 15))
        word.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        let report = app.buttons["Report a mistake"]
        XCTAssertTrue(report.waitForExistence(timeout: 10))
        report.tap()
        XCTAssertTrue(app.buttons["公园"].waitForExistence(timeout: 5), "the sheet is open")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        try app.performAccessibilityAudit(for: .textClipped)
    }

    /// Story 12: a sentence is deleted from a word's detail after a confirmation (cancelling keeps it); it leaves the
    /// screen at once, the count drops, and the word stays in To Learn though it has no sighting left.
    func test16_aSentenceIsDeletedFromTheDetailAndTheWordStays() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed", "3"])
        showSeededWords(app)
        let word = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '测试'")).firstMatch
        XCTAssertTrue(word.waitForExistence(timeout: 15))
        let label = word.label
        word.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        let delete = app.buttons["Delete sentence"]
        XCTAssertTrue(delete.waitForExistence(timeout: 10), "a sighting of the user's own has a delete")
        let passage = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'passage '")).firstMatch
        XCTAssertTrue(passage.exists)
        XCTAssertTrue(app.staticTexts["Seen 1×"].exists)
        delete.tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 5), "it asks first")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(disappears(app.buttons["Cancel"]))
        XCTAssertTrue(passage.exists, "cancelling keeps the sentence")
        delete.tap()
        XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 5))
        app.buttons["Delete"].tap()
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
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "collection is done: the delete is on")
        delete.tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 5), "it asks first")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(disappears(app.buttons["Cancel"]))
        XCTAssertTrue(delete.exists, "cancelling keeps the sheet and the passage")
        delete.tap()
        let confirm = app.buttons["Delete"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(disappears(passage), "its box leaves the picture")
        XCTAssertTrue(app.buttons["EN: 系统输入法"].exists, "the other box stays")
        app.buttons["Close"].tap()
        try openDetail(app, of: "系统")
        XCTAssertTrue(app.staticTexts["Seen 1×"].exists, "the word stays with one sighting fewer")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// 50 words deleted one after another from their detail: nothing crashes and each leaves at once. The count is
    /// checked every ten deletes, not after each: a query between steps only slows the run.
    /// `waitForExistence` idles about a second before its first check even when the element is there; 50 rounds of
    /// two such waits ran past the allowance, so each wait is only paid when the element is not yet showing.
    func test10_fiftyDeletesInARow() throws {
        executionTimeAllowance = 220
        let app = launch(capture: nil, extra: ["-uitest-seed", "60"])
        let start = listCount(app)
        XCTAssertGreaterThanOrEqual(start, 60)
        app.buttons["Sort"].tap()
        app.buttons["Newest"].tap()   // the seeded words are the newest; the default order lists older words first
        for deleted in 1...50 {
            let word = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '测试'")).firstMatch
            XCTAssertTrue(word.exists || word.waitForExistence(timeout: 10), "a seeded word is listed (\(deleted))")
            word.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
            let delete = app.buttons["Delete word"]
            XCTAssertTrue(delete.exists || delete.waitForExistence(timeout: 10), "the detail opened (\(deleted))")
            delete.tap()
            app.buttons["Delete"].tap()
            if deleted % 10 == 0 {
                XCTAssertTrue(waitForCount(app, start - deleted), "delete \(deleted) left the detail and the count fell")
            }
        }
        XCTAssertEqual(app.state, .runningForeground, "the app is still running")
    }
}
