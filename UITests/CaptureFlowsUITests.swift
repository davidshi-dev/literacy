import UIKit
import XCTest

/// The capture-to-list flows (001, 005, 007, 010): a captured screen is recognized by Vision, translated by the
/// app's UI-test translator (`App/Testing/UITestProfile`: Apple Translation doesn't run on the simulator),
/// collected, listed, merged, split, spoken and deleted, all on the real screens.
/// The captures are images the test draws itself, so the simulator's language doesn't matter.
/// Run through `tools/test.sh sim`, which also scans the app's container for stored images afterwards.
/// The tests run in name order and share one install (the list built by test02 is what the later tests use).
@MainActor
final class CaptureFlowsUITests: XCTestCase {
    private var current: XCUIApplication?

    override func setUp() {
        continueAfterFailure = false
    }

    /// A failed test leaves what the screen showed and the elements on it, to see why.
    override func tearDown() {
        guard (testRun?.totalFailureCount ?? 0) > 0 else { return }
        let dir = URL(fileURLWithPath: "/tmp/literacy-keyboard-shots")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = name.components(separatedBy: " ").last?.replacingOccurrences(of: "]", with: "") ?? "test"
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("FAILED-\(name).png"))
        try? current?.debugDescription.write(to: dir.appendingPathComponent("FAILED-\(name).txt"), atomically: true, encoding: .utf8)
    }

    // MARK: 001-screenshot-translate-and-capture

    /// D1: fresh install shows setup; About shows the dictionary's attribution.
    func test01_setupAndAbout() throws {
        let app = launch(capture: nil, extra: ["-uitest-fresh-setup"])
        XCTAssertTrue(app.navigationBars["Set up Literacy"].waitForExistence(timeout: 10), "setup is shown on a fresh install")
        shot("D1 setup")
        app.buttons["Done"].tap()
        openMore(app, "About")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'CC-CEDICT'")).firstMatch
            .waitForExistence(timeout: 5), "dictionary attribution shown")
        shot("D1 about")
    }

    /// D2: a capture opens its view, collects with no taps, and the words land in the list.
    func test02_captureCollectsWords() throws {
        let app = launch(capture: try fixture(.chinese))
        XCTAssertTrue(app.buttons["EN: 辅助功能"].waitForExistence(timeout: 20), "recognized and translated passage")
        let chip = summary(app)
        XCTAssertTrue(chip.waitForExistence(timeout: 10), "collection summary shown")
        shot("D2 summary")
        app.buttons["Close"].tap()
        XCTAssertGreaterThan(listCount(app), 10, "the screen's words are in To Learn")
        XCTAssertNotNil(row(app, "通用"), "a word from the screen is listed")
    }

    /// D3: the toggle switches between translation and original and back.
    func test03_toggle() throws {
        let app = launch(capture: try fixture(.chinese))
        let toggle = app.buttons["Show Original"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 20))
        toggle.tap()
        XCTAssertFalse(app.buttons["Show Original"].exists, "showing the original now")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show ' AND label != 'Show Original'")).firstMatch.exists)
    }

    /// D6: translating the same screen again adds nothing.
    func test04_sameScreenTwiceAddsNothing() throws {
        let app = launch(capture: nil)
        let before = listCount(app)
        let seen = try XCTUnwrap(row(app, "通用"), "word from the first capture").label
        app.terminate()
        let again = launch(capture: try fixture(.chinese))
        XCTAssertTrue(again.buttons["EN: 辅助功能"].waitForExistence(timeout: 20))
        again.buttons["Close"].tap()
        XCTAssertEqual(listCount(again), before, "no new words")
        XCTAssertEqual(row(again, "通用")?.label, seen, "no second sighting")
        shot("D6 list")
    }

    /// D11: a screen with no learning-language text says so and collects nothing.
    func test05_noLearningLanguage() throws {
        let app = launch(capture: nil)
        let before = listCount(app)
        app.terminate()
        let empty = launch(capture: try fixture(.english))
        XCTAssertTrue(empty.staticTexts.containing(NSPredicate(format: "label CONTAINS 'not detected'")).firstMatch
            .waitForExistence(timeout: 20), "language-not-detected prompt")
        shot("D11 not detected")
        empty.buttons["Close"].tap()
        XCTAssertEqual(listCount(empty), before)
    }

    /// D7: the word sheet has no save controls and shows counts; merging then splitting moves the word.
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
        shot("D7 word sheet")
        let first = app.staticTexts["主"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        swipeRowLeft(first)
        app.buttons["Merge ↓"].tap()
        let merged = app.staticTexts["主屏"]
        XCTAssertTrue(merged.waitForExistence(timeout: 5), "merged word shown")
        shot("D7 merged")
        swipeRowLeft(merged)
        app.buttons["Split"].tap()
        XCTAssertTrue(app.staticTexts["主"].waitForExistence(timeout: 5), "split back into characters")
        XCTAssertFalse(app.staticTexts["主屏"].exists)
        app.buttons["Done"].tap()
        app.buttons["Close"].tap()
        XCTAssertGreaterThan(listCount(app), 0)
    }

    /// D8: familiarity is set from the list row in two taps and persists across a relaunch.
    func test07_familiarityFromRow() throws {
        let app = launch(capture: nil)
        _ = listCount(app)
        let first = app.buttons.matching(NSPredicate(format: "label ENDSWITH '×'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        let word = String(first.label.prefix { $0 != "," })
        first.buttons["Unfamiliar"].firstMatch.tap()          // tap 1: open the menu
        app.buttons["3 · Know"].tap()                          // tap 2: pick the level
        XCTAssertTrue(app.buttons["Know"].firstMatch.waitForExistence(timeout: 5), "level shown on the row")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["Know"].firstMatch.waitForExistence(timeout: 10), "\(word) keeps its level after relaunch")
    }

    /// D9: filter by familiarity, sort by most seen, search.
    func test08_filterSortSearch() throws {
        let app = launch(capture: nil)
        let total = listCount(app)
        app.buttons["3"].tap()
        XCTAssertTrue(waitForCount(app, 1), "only the level-3 word is listed")
        shot("D9 filtered")
        app.buttons["All"].tap()
        XCTAssertTrue(waitForCount(app, total), "all words are listed again")

        app.buttons["Sort"].tap()
        app.buttons["Most seen"].tap()
        let top = app.buttons.matching(NSPredicate(format: "label ENDSWITH '×'")).firstMatch
        XCTAssertTrue(top.waitForExistence(timeout: 5))
        XCTAssertFalse(top.label.hasSuffix(" 1×") || top.label.hasSuffix(", 1×"), "the most seen word comes first")
        shot("D9 most seen")

        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("screen")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '幕,'")).firstMatch.waitForExistence(timeout: 5),
                      "a word whose definition mentions a screen is listed")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '与,'")).firstMatch.exists, "other words are hidden")
        shot("D9 search")
    }

    /// D10: an entry lists its sightings, and can be deleted after confirming.
    func test09_detailAndDelete() throws {
        let app = launch(capture: nil)
        let before = listCount(app)
        try XCTUnwrap(row(app, "通用")).coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Seen '")).firstMatch
            .waitForExistence(timeout: 5), "sightings section")
        shot("D10 detail")
        app.swipeUp()
        app.buttons["Delete word"].tap()
        app.buttons["Delete"].tap()
        XCTAssertTrue(waitForCount(app, before - 1), "the word is gone")
        XCTAssertNil(row(app, "通用"))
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

    /// 010: the speaker on a row speaks, shows stop, and stops on a second tap.
    func test13_speakAWordFromTheList() throws {
        let app = launch(capture: nil)
        _ = listCount(app)
        let speak = app.buttons["Speak"].firstMatch
        XCTAssertTrue(speak.waitForExistence(timeout: 10), "a speaker on a row")
        speak.tap()
        XCTAssertTrue(app.buttons["Stop speaking"].firstMatch.waitForExistence(timeout: 3), "it shows it is speaking")
        app.buttons["Stop speaking"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Speak"].firstMatch.waitForExistence(timeout: 3), "stopped")
    }

    /// 010 FR-010: without a voice the speakers are off and one notice says how to add it.
    func test14_noVoiceDisablesSpeakersAndSaysWhy() throws {
        let app = launch(capture: nil, voice: "absent")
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
        // Found by this audit: the To Learn list's text is clipped at this size (when its rows are long
        // enough). Expected until fixed; not strict, because it depends on which words the list holds.
        XCTExpectFailure("To Learn rows clip their text at the largest text size", strict: false) {
            try? app.performAccessibilityAudit(for: .textClipped)
        }
    }

    // MARK: 002-viewing-capture

    /// D2, D7: the To Learn list has a bottom bar whose big centre button opens the camera; Setup
    /// explains the camera.
    func test16_photoButtonAndSetup() throws {
        let app = launch(capture: nil)
        let photo = app.buttons["photoButton"]
        XCTAssertTrue(photo.waitForExistence(timeout: 10), "the photo button is on the To Learn screen")
        XCTAssertEqual(photo.label, "Open camera")
        XCTAssertEqual(photo.frame.midX, app.frame.midX, accuracy: 2, "centred")
        XCTAssertGreaterThanOrEqual(photo.frame.width, 60, "drawn as the primary control")
        shot("D2 bottom bar")
        openMore(app, "Setup")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'camera button'")).firstMatch
            .waitForExistence(timeout: 5), "setup explains the camera")
        shot("D7 setup")
    }

    // MARK: helpers

    /// The app with the UI tests' stand-ins for what the simulator lacks (App/Testing/UITestProfile).
    private func launch(capture: String?, translator: String = "installed", voice: String = "present",
                        extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-translator", translator, "-uitest-voice", voice] + extra
        if let capture { app.launchEnvironment["LITERACY_DEBUG_CAPTURE"] = capture }
        app.launch()
        current = app
        return app
    }

    /// The list row whose label starts with `word`, scrolling to find it.
    private func row(_ app: XCUIApplication, _ word: String) -> XCUIElement? {
        let match = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", word + ",")).firstMatch
        for _ in 0..<10 {
            if match.exists, match.isHittable { return match }
            app.swipeUp()
        }
        return nil
    }

    /// A short drag from the row's right edge, which reveals its trailing swipe actions without
    /// running the first one.
    private func swipeRowLeft(_ element: XCUIElement) {
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: 5, dy: 0.5))
        let end = element.coordinate(withNormalizedOffset: CGVector(dx: 2, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: end)
    }

    private func openMore(_ app: XCUIApplication, _ item: String) {
        let more = app.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout: 10) && more.isHittable, "the More menu is reachable")
        more.tap()
        let entry = app.buttons[item]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "\(item) is in the More menu")
        entry.tap()
    }

    /// N from the list's "To Learn (N)" title.
    private func listCount(_ app: XCUIApplication) -> Int {
        let title = app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'To Learn'")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10), "the To Learn list is showing")
        // "To Learn (26)", or "To Learn (1 of 26)" while a filter is on: the number shown is the first.
        let first = title.identifier.split(whereSeparator: { !$0.isNumber }).first
        return first.flatMap { Int($0) } ?? -1
    }

    /// The capture's "N words · M new" summary (a button when there are new words, plain text when there are none).
    private func summary(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ' new'")).firstMatch
    }

    /// Whether the list's title reaches `count` within 5 s.
    private func waitForCount(_ app: XCUIApplication, _ count: Int) -> Bool {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            let title = app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'To Learn'")).firstMatch
            if title.exists, title.identifier.split(whereSeparator: { !$0.isNumber }).first.flatMap({ Int($0) }) == count { return true }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return false
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private enum Screen { case english, chinese, missingPack, failing }

    /// A phone-sized white image with lines of text the app can read.
    private func fixture(_ screen: Screen) throws -> String {
        let lines: [(String, CGFloat)]
        switch screen {
        case .english: lines = [("Hello world, nothing to learn here", 500)]
        case .chinese:
            // A settings-like list: separate lines, each its own passage, one of them mixed with Latin letters.
            let rows = ["通用", "主屏幕与 App资源库", "辅助功能", "相机", "墙纸", "屏幕使用时间", "搜索", "电池",
                        "隐私与安全性", "显示与亮度", "控制中心", "语音控制", "通知", "声音与触感"]
            lines = rows.enumerated().map { ($1, 220 + CGFloat($0) * 150) }
        case .missingPack: lines = [("软件更新说明", 500), ("日期与时间设置", 700)]
        case .failing: lines = [("键盘与输入法", 500), ("语言与地区设置", 700)]
        }
        let size = CGSize(width: 1206, height: 2622)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 64), .foregroundColor: UIColor.black]
            for (text, y) in lines { (text as NSString).draw(at: CGPoint(x: 80, y: y), withAttributes: attrs) }
        }
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: "fixture-\(screen).png")
        try XCTUnwrap(image.pngData()).write(to: url)
        return url.path
    }
}
