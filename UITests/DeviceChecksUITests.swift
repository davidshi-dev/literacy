import UIKit
import XCTest

/// The device checklists (`specs/*/quickstart.md`) that a simulator can stand in for. Run through
/// `tools/simulator_checks.sh`, which sets the simulator to Chinese and reinstalls the app first:
/// the captures are real screenshots of the system's own Chinese screens (Settings, Home Screen).
/// The tests run in name order and share one install (the list built by test02 is what the later
/// tests use).
/// A simulator has no Action button, no translation packs and no airplane mode, so the checks that
/// need those stay open for the phone.
@MainActor
final class DeviceChecksUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: 001-screenshot-translate-and-capture

    /// D1: fresh install shows setup; About shows the dictionary's attribution.
    func test01_setupAndAbout() throws {
        let app = XCUIApplication()
        app.launch()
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
        let app = launch(capture: systemScreen(.settings))
        XCTAssertTrue(app.buttons["通用"].waitForExistence(timeout: 20), "recognized passage")
        let chip = app.staticTexts.containing(NSPredicate(format: "label CONTAINS ' new'")).firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 10), "collection summary shown")
        shot("D2 summary")
        app.buttons["Close"].tap()
        XCTAssertGreaterThan(listCount(app), 10, "the screen's words are in To Learn")
        XCTAssertNotNil(row(app, "通用"), "a word from the screen is listed")
    }

    /// D3: the toggle switches between translation and original and back.
    func test03_toggle() throws {
        let app = launch(capture: systemScreen(.settings))
        let toggle = app.buttons["Show Original"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 20))
        toggle.tap()
        XCTAssertFalse(app.buttons["Show Original"].exists, "showing the original now")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show ' AND label != 'Show Original'")).firstMatch.exists)
    }

    /// D6: translating the same screen again adds nothing.
    func test04_sameScreenTwiceAddsNothing() throws {
        let app = XCUIApplication()
        app.launch()
        let before = listCount(app)
        let seen = try XCTUnwrap(row(app, "通用"), "word from the first capture").label
        app.terminate()
        let again = launch(capture: systemScreen(.settings))
        XCTAssertTrue(again.buttons["通用"].waitForExistence(timeout: 20))
        sleep(3)
        again.buttons["Close"].tap()
        XCTAssertEqual(listCount(again), before, "no new words")
        XCTAssertEqual(row(again, "通用")?.label, seen, "no second sighting")
        shot("D6 list")
    }

    /// D11: a screen with no learning-language text says so and collects nothing.
    func test05_noLearningLanguage() throws {
        let app = XCUIApplication()
        app.launch()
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
        let app = launch(capture: systemScreen(.settings))
        let passage = app.buttons["主屏幕与 App资源库"]
        XCTAssertTrue(passage.waitForExistence(timeout: 20))
        sleep(3)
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
        sleep(1)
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
        let app = XCUIApplication()
        app.launch()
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
        let app = XCUIApplication()
        app.launch()
        let total = listCount(app)
        app.buttons["3"].tap()
        sleep(1)
        XCTAssertEqual(listCount(app), 1, "only the level-3 word is listed")
        shot("D9 filtered")
        app.buttons["All"].tap()
        XCTAssertEqual(listCount(app), total)

        app.buttons["Sort"].tap()
        app.buttons["Most seen"].tap()
        sleep(1)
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
        let app = XCUIApplication()
        app.launch()
        let before = listCount(app)
        try XCTUnwrap(row(app, "通用")).tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Seen '")).firstMatch
            .waitForExistence(timeout: 5), "sightings section")
        shot("D10 detail")
        app.swipeUp()
        app.buttons["Delete word"].tap()
        app.buttons["Delete"].tap()
        XCTAssertEqual(listCount(app), before - 1, "the word is gone")
        XCTAssertNil(row(app, "通用"))
    }

    // MARK: 005-language-selection

    /// D1, D2: on a phone set to Chinese the pair is Chinese → English and the app's own text is English.
    func test10_languagesOnChinesePhone() throws {
        let app = XCUIApplication()
        app.launch()
        _ = listCount(app)
        openMore(app, "Languages")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] 'Chinese (Simplified)'")).firstMatch
            .waitForExistence(timeout: 5), "learning language shown by its English name")
        XCTAssertTrue(app.buttons["My language, English"].exists, "native language is English, not the phone's Chinese")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'set back to English'")).firstMatch.exists)
        shot("005 D1 languages")
    }

    // MARK: helpers

    // MARK: 002-viewing-capture

    /// D2, D7: the To Learn list has a bottom bar whose big centre button opens the camera; Setup
    /// explains the camera.
    func test11_photoButtonAndSetup() throws {
        let app = XCUIApplication()
        app.launch()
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

    private func launch(capture: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["LITERACY_DEBUG_CAPTURE"] = capture
        app.launch()
        return app
    }

    /// The list row whose label starts with `word`, scrolling to find it.
    private func row(_ app: XCUIApplication, _ word: String) -> XCUIElement? {
        let match = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", word + ",")).firstMatch
        for _ in 0..<10 {
            if match.exists { return match }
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
        app.buttons["More"].tap()
        app.buttons[item].tap()
    }

    /// N from the list's "To Learn (N)" title.
    private func listCount(_ app: XCUIApplication) -> Int {
        let title = app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'To Learn'")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10), "the To Learn list is showing")
        let digits = title.identifier.filter(\.isNumber)
        return Int(digits) ?? -1
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private enum System { case settings, homeScreen }

    /// A real screenshot of one of the simulator's own screens, in its Chinese system language.
    private func systemScreen(_ screen: System) -> String {
        switch screen {
        case .settings:
            let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
            settings.launch()
            _ = settings.staticTexts["通用"].waitForExistence(timeout: 10)
        case .homeScreen:
            XCUIDevice.shared.press(.home)
            sleep(2)
        }
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: "system-\(screen).png")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url)
        return url.path
    }

    private enum Screen { case english }

    /// A phone-sized white image with lines of text the app can read.
    private func fixture(_ screen: Screen) throws -> String {
        let lines: [(String, CGFloat)]
        switch screen {
        case .english: lines = [("Hello world, nothing to learn here", 500)]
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
