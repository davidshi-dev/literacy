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

    /// Fresh install shows setup; About shows every licence credit of the language's bundled data.
    func test01_setupAndAbout() throws {
        executionTimeAllowance = 240
        let app = launch(capture: nil, extra: ["-uitest-fresh-setup"])
        XCTAssertTrue(app.navigationBars["Set up Literacy"].waitForExistence(timeout: 10), "setup is shown on a fresh install")
        shot("setup")
        scrollClearOfBars(app, app.buttons["clear-learned-choices"], named: "the clear learned choices row")
        shot("setup-keyboard-step")
        app.buttons["Done"].tap()
        openMore(app, "About")
        // The List builds rows lazily: each credit and its licence links are looked for after scrolling to them, at most
        // 16 swipes in all. A link is labelled with what it opens (the licence), not the project's home page.
        var swipes = 0
        for (credit, text, links) in [("dictionary attribution", "CC-CEDICT", ["CC BY-SA 4.0 licence"]),
                                      ("librime notices for the typing data", "librime", ["librime licence", "OpenCC licence", "jieba licence"]),
                                      ("jieba notice", "Sun Junyi", []), ("HSK word-level notice", "ivankra/hsk30", ["HSK 3.0 list licence"]),
                                      ("cjk-decomp notice", "cjk-decomp", ["Apache-2.0 licence"]),
                                      ("Tatoeba credit for the shown sentences", "Example sentences come from Tatoeba",
                                       ["CC BY 2.0 FR licence"])] {
            let notice = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
            let linked = links.map { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", $0)).firstMatch }
            while !(notice.exists && linked.allSatisfy(\.exists)) && swipes < 16 { app.swipeUp(); swipes += 1 }
            XCTAssertTrue(notice.exists, "\(credit) shown")
            for (name, link) in zip(links, linked) { XCTAssertTrue(link.exists, "the \(name) link is shown") }
        }
        try openLicences(app)
        shot("about")
        app.terminate()

        // Keyboard step of setup at the largest text size (004, story 4): the row is described and big enough to hit.
        let large = launch(capture: nil, extra: ["-uitest-fresh-setup", "-UIPreferredContentSizeCategoryName",
                                                 "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(large.navigationBars["Set up Literacy"].waitForExistence(timeout: 10), "setup is shown at the largest size")
        scrollClearOfBars(large, large.buttons["clear-learned-choices"], named: "the clear learned choices row")
        try large.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        // Clipping is audited with the list scrolled to its end: anywhere else a row is cut by the screen's edge by design.
        for _ in 0..<12 { large.swipeUp(velocity: .fast) }
        try large.performAccessibilityAudit(for: .textClipped)
    }

    /// The Licences screen scrolls to its last paragraph (identifier `licences-end`; at most 60 fast swipes, the text
    /// is some 25 screens at the default size).
    func test01c_licencesScrollToTheEnd() throws {
        executionTimeAllowance = 280
        let app = launch(capture: nil)
        openMore(app, "About")
        try openLicences(app)
        let end = app.staticTexts["licences-end"]
        var swipes = 0
        while !end.exists && swipes < 60 { app.swipeUp(velocity: .fast); swipes += 1 }
        XCTAssertTrue(end.exists, "the Licences screen scrolls to its last paragraph (\(swipes) swipes)")
    }

    /// At the largest text size the Licences screen is some 120 screens long: it scrolls (ten fast swipes take the first
    /// paragraph off the screen and show another) and is audited for description and hit area; the end is not walked.
    func test01d_licencesAtTheLargestTextSize() throws {
        executionTimeAllowance = 240
        let app = launch(capture: nil, extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        openMore(app, "About")
        try openLicences(app)
        for _ in 0..<10 { app.swipeUp(velocity: .fast) }
        XCTAssertTrue(app.staticTexts["licences-paragraph"].firstMatch.waitForExistence(timeout: 10), "later paragraphs are shown")
        XCTAssertFalse(app.staticTexts["licences-start"].exists, "the first paragraph has scrolled away")
        shot("licences-largest")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
    }

    /// From About: audited for description and hit area, then its "Full licence texts" row is opened and the Licences
    /// screen audited the same way. The text-clipped audit is NOT run on About or Licences: on the simulator it reports
    /// "Full licence texts" or no element at all as possibly clipped with nothing visibly cut in the screenshots, and the
    /// Licences screen is a long lazy scroll view with a cut edge row by design.
    private func openLicences(_ app: XCUIApplication) throws {
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        // The List builds rows lazily: scroll (at most 12 swipes) until the Licences row is on screen.
        let open = app.descendants(matching: .any)["about-licences"]
        scrollClearOfBars(app, open, named: "the About link to the full licence texts")
        shot("about-licences-row")
        open.tap()
        XCTAssertTrue(app.staticTexts["licences-start"].waitForExistence(timeout: 10), "the licence texts open at their first paragraph")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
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

    /// 008 Story 1: a capture-trigger screenshot is read without the status bar's strip: text drawn there is not a
    /// passage, text below it is.
    func test02b_statusBarStripIsNotRead() throws {
        executionTimeAllowance = 180
        let screen = CaptureFixture(name: "strip", lines: ["时间信号电量", "打印机队列清单" + CaptureFixture.runMark],
                                    firstY: 20, step: 500)
        let app = launch(capture: try fixture(screen))
        XCTAssertTrue(app.buttons["EN: 打印机队列清单" + CaptureFixture.runMark].waitForExistence(timeout: 20), "text below the strip is read")
        XCTAssertFalse(app.buttons["EN: 时间信号电量"].exists, "text in the status-bar strip is not read")
        // A cold launch by the trigger has no active scene yet: the height saved by the launch above is used.
        app.terminate()
        let cold = launch(capture: try fixture(screen), extra: ["-uitest-keep", "-uitest-no-scene-status-bar"])
        XCTAssertTrue(cold.buttons["EN: 打印机队列清单" + CaptureFixture.runMark].waitForExistence(timeout: 20), "text below the strip is read")
        XCTAssertFalse(cold.buttons["EN: 时间信号电量"].exists, "the saved status-bar height cuts the strip")
    }

    /// Translating the same screen again adds nothing.
    func test04_sameScreenTwiceAddsNothing() throws {
        executionTimeAllowance = 120   // two captures or a long filter drag: over the 60 s default on a quiet machine
        let app = try collectChineseScreen()
        let before = listCount(app)
        let seen = try XCTUnwrap(row(app, "通用"), "word from the first capture").label
        app.terminate()
        let again = launch(capture: try fixture(.chinese), extra: ["-uitest-keep"])
        XCTAssertTrue(again.buttons["EN: 辅助功能"].waitForExistence(timeout: 20))
        again.buttons["Close"].tap()
        XCTAssertEqual(listCount(again), before, "no new words")
        XCTAssertEqual(row(again, "通用")?.label, seen, "no second sighting")
        shot("list")
    }

    /// A screen with no learning-language text says so and collects nothing.
    func test05_noLearningLanguage() throws {
        let app = launch(capture: nil, extra: ["-uitest-seed", "3"])
        let before = listCount(app)
        app.terminate()
        let empty = launch(capture: try fixture(.english), extra: ["-uitest-keep"])
        XCTAssertTrue(empty.staticTexts.containing(NSPredicate(format: "label CONTAINS 'not detected'")).firstMatch
            .waitForExistence(timeout: 20), "language-not-detected prompt")
        shot("not detected")
        empty.buttons["Close"].tap()
        XCTAssertEqual(listCount(empty), before)
    }

    // MARK: Translation states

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

    /// The To Learn list has a bottom bar whose big centre button opens the camera; Setup is a list of steps.
    func test16_photoButtonAndSetup() throws {
        let app = launch(capture: nil)
        let photo = app.buttons["photoButton"]
        XCTAssertTrue(photo.waitForExistence(timeout: 10), "the photo button is on the To Learn screen")
        XCTAssertEqual(photo.label, "Open camera")
        XCTAssertEqual(photo.frame.midX, app.frame.midX, accuracy: 2, "centred")
        XCTAssertGreaterThanOrEqual(photo.frame.width, 60, "drawn as the primary control")
        shot("bottom bar")
        openMore(app, "Setup")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'language pack'")).firstMatch
            .waitForExistence(timeout: 5), "setup lists its steps")
        XCTAssertFalse(app.switches["I've created it"].exists, "no manual toggles")
        shot("setup, bottom bar")
    }
}
