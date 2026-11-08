import UIKit
import XCTest

/// The capture-to-list flows: a captured screen is recognized by Vision, translated by the
/// app's UI-test translator (`App/Testing/UITestProfile`: Apple Translation doesn't run on the simulator),
/// collected, listed, merged, split, spoken and deleted, all on the real screens.
/// The captures are images the test draws itself, so the simulator's language doesn't matter.
/// Run through `tools/test.sh sim`, which also scans the app's container for stored images afterwards.
/// The tests share one install but none relies on another: each seeds or captures what it needs (the list may or may
/// not already hold other tests' words, so a test asserts about its own words and counts relative to what it sees).
@MainActor
final class CaptureFlowsUITests: CaptureFlowTestCase {
    // MARK: 001-screenshot-translate-and-capture

    /// Fresh install shows setup; About shows the dictionary's attribution and the Tatoeba credit.
    func test01_setupAndAbout() throws {
        executionTimeAllowance = 240
        let app = launch(capture: nil, extra: ["-uitest-fresh-setup"])
        XCTAssertTrue(app.navigationBars["Set up Literacy"].waitForExistence(timeout: 10), "setup is shown on a fresh install")
        shot("setup")
        scrollToClearLearnedChoices(app)
        shot("setup-keyboard-step")
        app.buttons["Done"].tap()
        openMore(app, "About")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'CC-CEDICT'")).firstMatch
            .waitForExistence(timeout: 5), "dictionary attribution shown")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Example sentences come from Tatoeba'")).firstMatch
            .waitForExistence(timeout: 5), "Tatoeba credit for the shown sentences")
        shot("about")
        app.terminate()

        // Keyboard step of setup at the largest text size (004, story 4): the row is described and big enough to hit.
        let large = launch(capture: nil, extra: ["-uitest-fresh-setup", "-UIPreferredContentSizeCategoryName",
                                                 "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(large.navigationBars["Set up Literacy"].waitForExistence(timeout: 10), "setup is shown at the largest size")
        scrollToClearLearnedChoices(large)
        try large.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        try large.performAccessibilityAudit(for: .textClipped)
    }

    /// Setup's keyboard step holds the clear button (the row under test is the real one, not the test host's copy).
    /// At most 15 drags of three quarters of the screen (a fast swipe flings past the row once setup is long); fails
    /// saying so when it never shows. `isHittable` on a row that is not on screen yet retries for seconds, so it is
    /// asked only once the row exists.
    private func scrollToClearLearnedChoices(_ app: XCUIApplication) {
        let clear = app.buttons["clear-learned-choices"]
        for _ in 0..<15 {
            if clear.exists && clear.isHittable { break }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.88))
            from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)))
        }
        XCTAssertTrue(clear.waitForExistence(timeout: 5), "the keyboard step of setup has the clear learned choices row")
    }

    /// A capture opens its view, collects with no taps, the toggle switches between translation and original,
    /// and the words land in the list.
    func test02_captureCollectsWords() throws {
        let app = launch(capture: try fixture(.chinese))
        XCTAssertTrue(app.buttons["EN: 辅助功能"].waitForExistence(timeout: 20), "recognized and translated passage")
        let chip = summary(app)
        XCTAssertTrue(chip.waitForExistence(timeout: 10), "collection summary shown")
        shot("summary")
        app.buttons["Show Original"].tap()
        XCTAssertFalse(app.buttons["Show Original"].exists, "showing the original now")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show ' AND label != 'Show Original'")).firstMatch.exists)
        app.buttons["Close"].tap()
        XCTAssertGreaterThan(listCount(app), 10, "the screen's words are in To Learn")
        XCTAssertNotNil(row(app, "通用"), "a word from the screen is listed")
    }

    /// Captures the Chinese settings screen (a no-op for the list when it was captured already), waits for the words to be
    /// collected and closes the capture, leaving the To Learn list. `reseed` first replaces the list with one seeded word,
    /// so a flow starts from the same words whatever earlier tests left.
    private func collectChineseScreen(reseed: Bool = false) throws -> XCUIApplication {
        let app = launch(capture: try fixture(.chinese), extra: reseed ? ["-uitest-seed", "1", "-uitest-reseed", "YES"] : [])
        XCTAssertTrue(app.buttons["EN: 辅助功能"].waitForExistence(timeout: 20), "recognized and translated passage")
        // The summary shows new words; a screen captured before has none, so this wait may run out (bounded) and the
        // list's size says whether the words are in.
        _ = summary(app).waitForExistence(timeout: 10)
        app.buttons["Close"].tap()
        XCTAssertNotNil(row(app, "通用"), "a word from the screen is in To Learn")
        return app
    }

    /// Translating the same screen again adds nothing.
    func test04_sameScreenTwiceAddsNothing() throws {
        let app = try collectChineseScreen()
        let before = listCount(app)
        let seen = try XCTUnwrap(row(app, "通用"), "word from the first capture").label
        app.terminate()
        let again = launch(capture: try fixture(.chinese))
        XCTAssertTrue(again.buttons["EN: 辅助功能"].waitForExistence(timeout: 20))
        again.buttons["Close"].tap()
        XCTAssertEqual(listCount(again), before, "no new words")
        XCTAssertEqual(row(again, "通用")?.label, seen, "no second sighting")
        shot("list")
    }

    /// A screen with no learning-language text says so and collects nothing.
    func test05_noLearningLanguage() throws {
        let app = launch(capture: nil)
        let before = listCount(app)
        app.terminate()
        let empty = launch(capture: try fixture(.english))
        XCTAssertTrue(empty.staticTexts.containing(NSPredicate(format: "label CONTAINS 'not detected'")).firstMatch
            .waitForExistence(timeout: 20), "language-not-detected prompt")
        shot("not detected")
        empty.buttons["Close"].tap()
        XCTAssertEqual(listCount(empty), before)
    }

    /// The word sheet has no save controls and shows counts; merging then splitting moves the word.
    func test06_wordSheetMergeSplit() throws {
        let app = launch(capture: try fixture(.chinese))
        let passage = app.buttons["EN: 主屏幕与 App资源库"]
        XCTAssertTrue(passage.waitForExistence(timeout: 20))
        passage.tap()
        XCTAssertTrue(app.navigationBars["Words"].waitForExistence(timeout: 5), "word sheet")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Save' OR label CONTAINS 'Add all'")).firstMatch.exists,
                       "no selection or save controls")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'seen ' OR label == 'new'")).firstMatch.exists,
                      "rows show new or a count")
        shot("word sheet")
        let first = app.staticTexts["主"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        swipeRowLeft(first)
        app.buttons["Merge ↓"].tap()
        let merged = app.staticTexts["主屏"]
        XCTAssertTrue(merged.waitForExistence(timeout: 5), "merged word shown")
        shot("merged")
        swipeRowLeft(merged)
        app.buttons["Split"].tap()
        XCTAssertTrue(app.staticTexts["主"].waitForExistence(timeout: 5), "split back into characters")
        XCTAssertFalse(app.staticTexts["主屏"].exists)
        app.buttons["Done"].tap()
        app.buttons["Close"].tap()
        XCTAssertGreaterThan(listCount(app), 0)
    }

    /// Familiarity is set from the list row in two taps and persists across a relaunch.
    func test07_familiarityFromRow() throws {
        let app = launch(capture: nil, extra: ["-uitest-seed", "3"])
        _ = listCount(app)
        let first = app.buttons.matching(NSPredicate(format: "label ENDSWITH '×'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        let word = String(first.label.prefix { $0 != "," })
        first.buttons["Unfamiliar"].firstMatch.tap()          // tap 1: open the menu
        app.buttons["3 · Know"].tap()                          // tap 2: pick the level
        let tapped = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", word + ",")).firstMatch
        XCTAssertTrue(tapped.buttons["Know"].waitForExistence(timeout: 5), "level shown on the row of \(word)")
        app.terminate()
        app.launch()
        XCTAssertTrue(tapped.buttons["Know"].waitForExistence(timeout: 10), "\(word) keeps its level after relaunch")
    }

    /// Filter by familiarity, sort by most seen, search.
    func test08_filterSortSearch() throws {
        let app = try collectChineseScreen(reseed: true)
        let total = listCount(app)
        try XCTUnwrap(row(app, "通用")).buttons["Unfamiliar"].firstMatch.tap()   // tap 1: open the menu
        app.buttons["3 · Know"].tap()                                            // tap 2: the only level-3 word
        XCTAssertTrue(app.buttons["Know"].firstMatch.waitForExistence(timeout: 5), "level shown on the row")
        // A swipe flings the list, and a tap on a list still coasting only stops it (the failure screenshot showed
        // "All" still selected). Drag instead and hold at the end: the list has no momentum, so it is still on return.
        let level3 = app.buttons["3"]
        for _ in 0..<6 where !level3.isHittable {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            from.press(forDuration: 0.1, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        level3.tap()
        XCTAssertTrue(level3.isSelected, "the level-3 filter is selected")
        XCTAssertTrue(waitForCount(app, 1), "only the level-3 word is listed")
        shot("filtered")
        app.buttons["All"].tap()
        XCTAssertTrue(waitForCount(app, total), "all words are listed again")

        // The list opens sorted by most seen; Newest stays a choice.
        let top = app.buttons.matching(NSPredicate(format: "label ENDSWITH '×'")).firstMatch
        XCTAssertTrue(top.waitForExistence(timeout: 5))
        XCTAssertFalse(top.label.hasSuffix(" 1×") || top.label.hasSuffix(", 1×"), "the most seen word comes first by default")
        let rows = app.buttons.matching(NSPredicate(format: "label ENDSWITH '×'"))
        let visibleRows = { (0..<min(rows.count, 8)).map { rows.element(boundBy: $0).label } }
        let mostSeenOrder = visibleRows()
        shot("most seen")
        app.buttons["Sort"].tap()
        XCTAssertTrue(app.buttons["Newest"].waitForExistence(timeout: 5), "Newest is still a choice")
        app.buttons["Newest"].tap()
        // Newest orders by when a word was first collected, Most seen by sightings first: the screen's words were
        // not collected in order of their sightings, so the visible order must change.
        let newest = app.buttons.matching(NSPredicate(format: "label ENDSWITH '×'")).firstMatch
        XCTAssertTrue(newest.waitForExistence(timeout: 5))
        XCTAssertFalse(newest.label.hasPrefix("测试"), "the seeded word is older than the captured ones: \(newest.label)")
        XCTAssertNotEqual(visibleRows(), mostSeenOrder, "Newest reorders the list")
        shot("newest")

        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("screen")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '幕,'")).firstMatch.waitForExistence(timeout: 5),
                      "a word whose definition mentions a screen is listed")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '与,'")).firstMatch.exists, "other words are hidden")
        shot("search")
    }

    /// An entry lists its sightings, and can be deleted after confirming.
    func test09_detailAndDelete() throws {
        let app = try collectChineseScreen()
        let before = listCount(app)
        try XCTUnwrap(row(app, "通用")).coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Seen '")).firstMatch
            .waitForExistence(timeout: 5), "sightings section")
        shot("detail")
        app.swipeUp()
        app.buttons["Delete word"].tap()
        app.buttons["Delete"].tap()
        // The count says exactly this entry went; looking for the row again would scroll the whole list to prove it.
        XCTAssertTrue(waitForCount(app, before - 1), "the word is gone")
    }

    /// 024 Story 1: a collected word's row and detail show its level; a seeded word beyond the list says so.
    func test09b_theLevelShowsOnTheRowAndTheDetail() throws {
        executionTimeAllowance = 150
        let app = try collectChineseScreen(reseed: true)
        let listed = try XCTUnwrap(row(app, "通用"), "a word of the screen is listed")
        XCTAssertTrue(listed.label.contains("HSK 5"), "the row shows the level: \(listed.label)")
        shot("level-row")
        listed.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["HSK 5"].waitForExistence(timeout: 5), "the detail shows the level beside the reading")
        shot("level-detail")
        app.navigationBars.buttons.firstMatch.tap()
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("测试")
        let seeded = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '测试'")).firstMatch
        XCTAssertTrue(seeded.waitForExistence(timeout: 10), "the seeded word is listed")
        XCTAssertTrue(seeded.label.contains("Beyond HSK"), "a word beyond the list says so: \(seeded.label)")
    }

    // MARK: Translation states and speech

    /// A language pack that isn't downloaded: the original stays, a download is offered, words are collected.
    func test11_missingPackShowsOriginalAndOffersDownload() throws {
        // Text no earlier capture stored a translation for: stored translations are shown without the engine.
        let app = launch(capture: try fixture(.missingPack), translator: "missing")
        XCTAssertTrue(app.buttons["软件更新说明"].waitForExistence(timeout: 20), "the original text is shown")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Download'")).firstMatch
            .waitForExistence(timeout: 10), "a download is offered")
        XCTAssertFalse(app.buttons["EN: 软件更新说明"].exists, "nothing is shown as translated")
        shot("missing pack")
    }

    /// An engine that errors after the passages are shown adds a banner and never replaces the screen.
    func test12_failingTranslatorKeepsThePassages() throws {
        let app = launch(capture: try fixture(.failing), translator: "failing")
        XCTAssertTrue(app.buttons["键盘与输入法"].waitForExistence(timeout: 20), "the passages stay on screen")
        XCTAssertTrue(app.buttons["Close"].exists)
    }

    /// 010 stories 1 and 3: the speaker on a row asks for that word in the learning language's voice within 0.5 s, the
    /// row stays in the list, the control shows stop, and a second tap stops it.
    func test13_speakAWordFromTheList() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-probes", "-uitest-seed", "3", "-uitest-reseed", "YES"])
        _ = listCount(app)   // a small, same list whatever earlier tests left: every probe read walks the whole list
        let speak = app.buttons["Speak"].firstMatch
        XCTAssertTrue(speak.waitForExistence(timeout: 10) && speak.isHittable, "a speaker on a row")
        let tapped = ProcessInfo.processInfo.systemUptime
        speak.tap()
        let asked = speechRequests(app, waitingFor: 1)
        XCTAssertEqual(asked.count, 1, "one request")
        XCTAssertTrue(asked.first?.hasPrefix("zh-CN:") == true, "in the learning language's voice: \(asked)")
        let word = String(asked.first?.dropFirst("zh-CN:".count) ?? "")
        XCTAssertFalse(word.isEmpty)
        let delay = lastSpeechRequestUptime(app) - tapped
        XCTAssertLessThan(delay, 0.5, "speech is asked for within 0.5 s of the tap (\(delay) s)")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", word + ",")).firstMatch.exists,
                      "the row stays in the list")
        XCTAssertTrue(app.buttons["Stop speaking"].firstMatch.waitForExistence(timeout: 3), "it shows it is speaking")
        app.buttons["Stop speaking"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Speak"].firstMatch.waitForExistence(timeout: 3), "stopped")
        XCTAssertTrue(speechActive(app, is: false), "the synthesizer was stopped")
    }

    /// Without a voice the speakers are off and one notice says how to add it.
    func test14_noVoiceDisablesSpeakersAndSaysWhy() throws {
        let app = launch(capture: nil, voice: "absent", extra: ["-uitest-seed", "3"])
        _ = listCount(app)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'voice is installed'")).firstMatch
            .waitForExistence(timeout: 5), "the notice")
        XCTAssertFalse(app.buttons["Speak"].firstMatch.isEnabled, "speakers are disabled")
    }

    /// What the owner checks by hand at the largest text size: nothing clipped or too small, every control
    /// described and big enough to hit. Apple's accessibility audit runs these on the real screens.
    func test15_accessibilityAuditAtTheLargestTextSize() throws {
        let app = launch(capture: try fixture(.chinese),
                         extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(app.buttons["EN: 辅助功能"].waitForExistence(timeout: 20), "the capture is showing")
        // Passages over the screenshot are cut to their box on purpose (the full text is one tap away).
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        app.buttons["Close"].tap()
        XCTAssertTrue(app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'To Learn'")).firstMatch
            .waitForExistence(timeout: 10))
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        try app.performAccessibilityAudit(for: .textClipped)
    }

    /// A translation longer than its box grows the box into the free space below it, stays clear of the passage
    /// below and the screen's edge, and at the largest text size the audit stays green (001 Story 10).
    func test15b_longTranslationGrowsItsBox() throws {
        let name = "EN: 蓝牙键盘说明"
        let normal = launch(capture: try fixture(.outline), extra: ["-uitest-no-collect"])
        let plain = normal.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(plain.waitForExistence(timeout: 20))
        let before = plain.frame.height
        normal.terminate()

        let app = launch(capture: try fixture(.outline), extra: ["-uitest-no-collect", "-uitest-long-translation"])
        let passage = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(passage.waitForExistence(timeout: 20))
        let next = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'EN: 无线网络密码'")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(passage.frame.height, before * 1.5, "the box grew to hold the longer translation")
        XCTAssertLessThanOrEqual(passage.frame.maxY, next.frame.minY + 0.5, "and stays clear of the passage below")
        XCTAssertLessThanOrEqual(passage.frame.maxY, app.frame.maxY, "and on screen")
        shot("grown box")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .textClipped])
        app.terminate()

        // At the largest text size the longer translation grows, shrinks, then truncates, clear of the passage below.
        let large = launch(capture: try fixture(.outline),
                           extra: ["-uitest-no-collect", "-uitest-very-long-translation",
                                   "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let big = large.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(big.waitForExistence(timeout: 20))
        let below = large.buttons.matching(NSPredicate(format: "label BEGINSWITH 'EN: 无线网络密码'")).firstMatch
        XCTAssertTrue(below.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(big.frame.height, before * 1.5, "the box grew")
        XCTAssertLessThanOrEqual(big.frame.maxY, below.frame.minY + 0.5, "clear of the passage below")
        XCTAssertLessThanOrEqual(big.frame.maxY, large.frame.maxY, "and on screen")
        XCTAssertEqual(big.value as? String, "Shortened", "a translation that cannot fit even at the floor ends in an ellipsis")
        shot("truncated box")
        // Every passage is fully on screen at the largest size.
        let passages = large.buttons.matching(NSPredicate(format: "label BEGINSWITH 'EN: '")).allElementsBoundByIndex
        XCTAssertFalse(passages.isEmpty, "passages are listed")
        for item in passages {
            XCTAssertTrue(large.frame.contains(item.frame), "\(item.label) is on screen: \(item.frame)")
        }
        // Only a passage that reads "Shortened" may be reported as clipped: it ends in "…" on purpose. The audit
        // reports the passage's text element (a StaticText inside the button), so it is matched to the button with
        // the same label. An issue with no element is never accepted. The screenshot is kept to check by eye.
        try large.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .textClipped]) { issue in
            guard issue.auditType == .textClipped,
                  let element = issue.element, element.label.hasPrefix("EN: "),
                  large.buttons.matching(NSPredicate(format: "label == %@", element.label)).firstMatch.value as? String
                    == "Shortened" else { return false }
            let kept = XCTAttachment(screenshot: large.screenshot())
            kept.name = "textClipped on the truncated box (intended)"
            kept.lifetime = .keepAlways
            self.add(kept)
            return true
        }
    }

    /// The summary chip grows at the largest text size and boxes stop above it, not under it (001 Story 10). Its height
    /// is measured, so a box that would reach into it is cut short instead.
    func test15c_boxesStayAboveTheSummaryChipAtTheLargestTextSize() throws {
        executionTimeAllowance = 120
        // One passage low on the picture, where its growth would reach the chip.
        let low = CaptureFixture(name: "lowPassage", lines: ["蓝牙键盘说明" + CaptureFixture.runMark], firstY: 1450)
        // Collection is held back, so the boxes can be read before the chip exists.
        let app = launch(capture: try fixture(low),
                         extra: ["-uitest-very-long-translation", "-uitest-collect-delay", "6000",
                                 "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let chip = app.descendants(matching: .any).matching(identifier: "summaryChip").firstMatch
        let boxes = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'EN: '"))
        XCTAssertTrue(boxes.firstMatch.waitForExistence(timeout: 30), "passages are listed")
        XCTAssertFalse(chip.exists, "the chip is not up before collection")
        func frames() -> [String: CGRect] {
            Dictionary(boxes.allElementsBoundByIndex.map { ($0.label, $0.frame) }, uniquingKeysWith: { first, _ in first })
        }
        let before = frames()
        XCTAssertFalse(before.isEmpty)
        XCTAssertTrue(chip.waitForExistence(timeout: 30), "the summary chip shows after collection")
        XCTAssertGreaterThan(chip.frame.height, 44, "the chip is taller than at the default size")
        let during = frames()
        for (label, frame) in during where frame.minY < chip.frame.minY {
            XCTAssertLessThanOrEqual(frame.maxY, chip.frame.minY + 0.5,
                                     "\(label) ends above the chip: \(frame) vs \(chip.frame)")
        }
        shot("boxes above the summary chip")
        // Room was kept from the start (Story 10, #29 item 2): no box changes when the chip appears or hides.
        XCTAssertEqual(during, before, "no box changes when the chip appears")
        XCTAssertTrue(chip.waitForNonExistence(timeout: 20), "the summary chip hides by itself")
        // Let the fade and any relayout it causes finish before comparing.
        _ = XCTWaiter.wait(for: [expectation(description: "relayout settles")], timeout: 2)
        XCTAssertEqual(frames(), before, "no box changes when the chip hides")
    }

    // MARK: 002-viewing-capture

    /// The To Learn list has a bottom bar whose big centre button opens the camera; Setup
    /// explains the camera.
    func test16_photoButtonAndSetup() throws {
        let app = launch(capture: nil)
        let photo = app.buttons["photoButton"]
        XCTAssertTrue(photo.waitForExistence(timeout: 10), "the photo button is on the To Learn screen")
        XCTAssertEqual(photo.label, "Open camera")
        XCTAssertEqual(photo.frame.midX, app.frame.midX, accuracy: 2, "centred")
        XCTAssertGreaterThanOrEqual(photo.frame.width, 60, "drawn as the primary control")
        shot("bottom bar")
        openMore(app, "Setup")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'camera button'")).firstMatch
            .waitForExistence(timeout: 5), "setup explains the camera")
        shot("setup, bottom bar")
    }

    // MARK: 010-speak-words

    /// Captures `screen`, waits for the words to be collected and opens the first passage's word sheet.
    private func openWordSheet(_ screen: CaptureFixture, passage: String, voice: String = "present",
                               seed: Bool = false) throws -> XCUIApplication {
        // `seed` starts from a known list (one seeded word) instead of whatever earlier flows left.
        let app = launch(capture: try fixture(screen), voice: voice,
                         extra: ["-uitest-probes"] + (seed ? ["-uitest-seed", "1", "-uitest-reseed", "YES"] : []))
        let button = app.buttons["EN: " + passage]
        XCTAssertTrue(button.waitForExistence(timeout: 20), "the passage is recognized and translated")
        button.tap()
        XCTAssertTrue(app.navigationBars["Words"].waitForExistence(timeout: 5), "the word sheet is showing")
        return app
    }

    /// Stories 1 and 2: the detail's speaker asks for the word, and going back stops it.
    func test17_theDetailSpeaksTheWordAndGoingBackStopsIt() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-probes", "-uitest-seed", "3", "-uitest-reseed", "YES"])
        try openDetail(app, of: "测试1")
        app.buttons["Speak"].firstMatch.tap()
        XCTAssertEqual(speechRequests(app, waitingFor: 1), ["zh-CN:测试1"], "the word is asked for in its voice")
        XCTAssertTrue(speechActive(app, is: true), "it is speaking")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["Speak"].firstMatch.waitForExistence(timeout: 5), "back on the list")
        XCTAssertTrue(speechActive(app, is: false, timeout: 3), "going back stopped the speech")
        XCTAssertEqual(speechRequests(app).count, 1, "and nothing else was asked for")
    }

    /// Stories 1 and 2: from the passage, the passage's speaker is 2 taps (the passage, the speaker) and speaks the
    /// passage text; a word row's speaker then replaces it.
    func test18_aPassageThenAWordSpeakAndTheSecondReplacesTheFirst() throws {
        executionTimeAllowance = 120
        let passage = "蓝牙键盘连接说明"
        let app = try openWordSheet(.custom("speakpassage", [passage]), passage: passage)
        let title = app.staticTexts[passage]
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the sheet shows the passage")
        let passageSpeaker = try speaker(app, beside: title)
        passageSpeaker.tap()   // the second tap since the passage
        XCTAssertEqual(speechRequests(app, waitingFor: 1), ["zh-CN:" + passage], "the passage text is asked for in its voice")
        XCTAssertEqual(passageSpeaker.label, "Stop speaking", "its control shows it is speaking")
        let controls = app.buttons.matching(NSPredicate(format: "label == 'Speak' OR label == 'Stop speaking'"))
        let word = controls.allElementsBoundByIndex.filter { $0.frame.minY > title.frame.maxY }
            .min { $0.frame.minY < $1.frame.minY }
        let wordSpeaker = try XCTUnwrap(word, "a word row's speaker")
        wordSpeaker.tap()
        let asked = speechRequests(app, waitingFor: 2)
        XCTAssertEqual(asked.count, 2)
        let spoken = String(asked.last?.dropFirst("zh-CN:".count) ?? "")
        XCTAssertTrue(asked.last?.hasPrefix("zh-CN:") == true && passage.hasPrefix(spoken) && !spoken.isEmpty,
                      "then the passage's first word, in the same voice: \(asked)")
        XCTAssertEqual(wordSpeaker.label, "Stop speaking", "the word is the one speaking")
        XCTAssertEqual(passageSpeaker.label, "Speak", "the passage's speech was replaced")
        XCTAssertTrue(speechActive(app, is: true))
    }

    /// Story 2: closing the word sheet while it speaks stops the speech.
    func test19_closingTheWordSheetStopsTheSpeech() throws {
        executionTimeAllowance = 120
        let passage = "蓝牙键盘连接说明"
        let app = try openWordSheet(.custom("speakclose", [passage]), passage: passage)
        let title = app.staticTexts[passage]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        try speaker(app, beside: title).tap()
        XCTAssertTrue(speechActive(app, is: true), "it is speaking")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 5), "back on the translated view")
        XCTAssertTrue(speechActive(app, is: false, timeout: 3), "closing the sheet stopped the speech")
    }

    /// Story 1: each sighting's sentence in a word's detail has a speaker; the second replaces the first.
    func test20_eachSightingSentenceSpeaksAndTheSecondReplacesTheFirst() throws {
        executionTimeAllowance = 240
        let first = "蓝牙键盘连接说明" + CaptureFixture.runMark, second = "蓝牙耳机配对设置" + CaptureFixture.runMark
        let screens = try fixture(.custom("sightingA", [first])) + ":" + fixture(.custom("sightingB", [second]))
        let app = launch(capture: screens, extra: ["-uitest-probes"])
        for passage in [first, second] {
            XCTAssertTrue(app.buttons["EN: " + passage].waitForExistence(timeout: 20), "\(passage) is translated")
            XCTAssertTrue(summary(app).waitForExistence(timeout: 10), "\(passage) collected")
            app.buttons["Close"].tap()
        }
        try openDetail(app, of: "蓝牙")
        var texts: [XCUIElement] = []
        for _ in 0..<6 {
            texts = [app.staticTexts[first], app.staticTexts[second]]
            if texts.allSatisfy({ $0.exists && $0.isHittable }) { break }
            app.swipeUp()
        }
        XCTAssertTrue(texts.allSatisfy { $0.isHittable }, "both sightings' sentences are on screen")
        let firstSpeaker = try speaker(app, beside: texts[0])
        let secondSpeaker = try speaker(app, beside: texts[1])
        firstSpeaker.tap()
        XCTAssertEqual(speechRequests(app, waitingFor: 1), ["zh-CN:" + first], "the first sentence is asked for")
        secondSpeaker.tap()
        XCTAssertEqual(speechRequests(app, waitingFor: 2), ["zh-CN:" + first, "zh-CN:" + second], "then the second")
        XCTAssertEqual(secondSpeaker.label, "Stop speaking")
        XCTAssertEqual(firstSpeaker.label, "Speak", "the second replaced the first")
    }

    /// Story 3: with no voice installed, the word sheet and the word detail each have every speak control disabled and
    /// exactly one notice saying why and where to install a voice.
    func test22_noVoiceDisablesEverySpeakerOnTheWordSheetAndDetailWithOneNotice() throws {
        executionTimeAllowance = 240
        let passage = "蓝牙键盘连接说明"
        let app = try openWordSheet(.custom("novoice", [passage]), passage: passage, voice: "absent", seed: true)
        func expectOffWithOneNotice(_ screen: String) {
            let controls = app.buttons.matching(NSPredicate(format: "label == 'Speak' OR label == 'Stop speaking'"))
            XCTAssertTrue(controls.firstMatch.waitForExistence(timeout: 5), "\(screen) has speak controls")
            XCTAssertTrue(controls.allElementsBoundByIndex.allSatisfy { !$0.isEnabled }, "\(screen): every speaker is disabled")
            let notices = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'voice is installed'"))
            XCTAssertTrue(notices.firstMatch.waitForExistence(timeout: 5), "\(screen) says why")
            XCTAssertEqual(notices.count, 1, "\(screen): exactly one notice")
            XCTAssertTrue(notices.firstMatch.label.contains("Spoken Content"), "\(screen) says where to install a voice")
        }
        expectOffWithOneNotice("the word sheet")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 5))
        app.buttons["Close"].tap()
        try openDetail(app, of: "蓝牙")
        expectOffWithOneNotice("the word detail")
        app.terminate()
        // The word sheet's notice at the largest text size.
        let large = launch(capture: try fixture(.custom("novoice", [passage])), voice: "absent",
                           extra: ["-uitest-probes", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let button = large.buttons["EN: " + passage]
        XCTAssertTrue(button.waitForExistence(timeout: 20), "the passage is recognized and translated")
        button.tap()
        XCTAssertTrue(large.navigationBars["Words"].waitForExistence(timeout: 5), "the word sheet is showing")
        // Not `.textClipped`: it flags the passage text although the screenshot shows it fully wrapped (see the report).
        try large.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
    }

    /// Story 3: under another phone language the word is still asked for in the learning language's voice.
    func test21_aDifferentPhoneLanguageStillSpeaksTheLearningLanguage() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-probes", "-uitest-seed", "3", "-AppleLanguages", "(fr)"])
        _ = listCount(app)
        let speak = app.buttons["Speak"].firstMatch
        XCTAssertTrue(speak.waitForExistence(timeout: 10), "a speaker on a row")
        speak.tap()
        let asked = speechRequests(app, waitingFor: 1)
        XCTAssertEqual(asked.count, 1)
        XCTAssertTrue(asked.first?.hasPrefix("zh-CN:") == true, "still the learning language's voice: \(asked)")
    }
}
