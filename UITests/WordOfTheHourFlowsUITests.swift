import XCTest

/// The word of the hour (017-daily-word): what the app does with the words a widget has shown, its settings, and the
/// widget's drawing. The simulator cannot place a widget, so the schedule is seeded (`-uitest-word-seed`: 天气 with an
/// example sentence, 朋友 and 学习, shown in the last three hours and not yet collected), the widget's link is handed
/// to the app at launch (`-uitest-word-open`) and the views are drawn by the gallery (`-uitest-word-widget`).
@MainActor
final class WordOfTheHourFlowsUITests: CaptureFlowTestCase {
    private let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    private func entry(_ app: XCUIApplication, _ word: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", word)).firstMatch
    }

    /// Story 1: words shown but not yet collected are in the list the first time it opens, because collection
    /// runs before the list reads.
    func test01_theShownWordsAreInTheListTheFirstTimeItOpens() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-word-seed", "YES"])
        for word in ["天气", "朋友", "学习"] {
            XCTAssertTrue(entry(app, word).waitForExistence(timeout: 20), "\(word) is in the list at first sight")
        }
    }

    /// Story 1: the link on the widget opens the word's entry with its example sentence and a speak control.
    func test02_theWidgetsLinkOpensTheWordWithItsExample() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-word-seed", "YES", "-uitest-word-open", "YES"])
        let example = app.staticTexts.containing(NSPredicate(format: "label CONTAINS '今天天气很好'")).firstMatch
        XCTAssertTrue(example.waitForExistence(timeout: 20), "the word's example sentence is on its detail")
        XCTAssertTrue(app.staticTexts["天气"].exists, "the detail is for the linked word")
        XCTAssertTrue(app.buttons["Speak"].firstMatch.exists, "the detail has a speak control")
        shot("word-detail")
    }

    /// Story 1: the waking-hours rows are in setup, and the last hour is chosen only from the first on.
    func test03_theWakingHoursRowsExistAndTheLastCannotPrecedeTheFirst() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-fresh-setup"])
        let first = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'First word'")).firstMatch
        let last = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Last word'")).firstMatch
        let perMonth = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Words per month'")).firstMatch
        // Scroll (bounded) until the last section's row is on screen; the rows above it are then in reach.
        for _ in 0..<15 where !(perMonth.exists && perMonth.isHittable) { app.swipeUp() }
        XCTAssertTrue(perMonth.waitForExistence(timeout: 5), "the words-per-month row is in setup")
        if !last.isHittable { app.swipeDown() }
        XCTAssertTrue(first.waitForExistence(timeout: 5), "the first-hour row is in setup")
        XCTAssertTrue(last.waitForExistence(timeout: 5) && last.isHittable, "the last-hour row is in setup")
        last.tap()
        let hours = app.buttons.matching(NSPredicate(format: "label MATCHES '[0-9]+.*(AM|PM)'"))
        XCTAssertTrue(hours.firstMatch.waitForExistence(timeout: 5), "the last-hour menu lists hours")
        // The default first hour is 8 AM: no earlier AM hour is offered.
        let earlier = app.buttons.matching(NSPredicate(format: "label MATCHES '([1-7])[^0-9].*AM'"))
        XCTAssertEqual(earlier.count, 0, "no hour before the first (8 AM) is offered as the last")
        shot("last-hour-menu")
    }

    /// The gallery's meaning too long for the room beside the word (App/Testing/WordWidgetGallery.swift).
    private let longMeaning = "test a very long meaning that cannot fit in the room beside the word however small its text"

    /// Story 1: the widget layouts, drawn by the gallery at default and the largest text size, pass the audit. On the
    /// lock screen the word is its own element in a square as tall as the widget (so much taller than the reading
    /// line, whatever the text size), one character fills the square, two to four sit at half its height, and the
    /// reading and the meaning are read with it (a word with no reading: word and meaning).
    func test04_theWidgetsDrawAtDefaultAndLargestTextAndPassTheAudit() throws {
        executionTimeAllowance = 150
        for (name, extra) in [("default", [String]()), ("largest", largest)] {
            let app = launch(capture: nil, extra: ["-uitest-word-widget", "YES"] + extra)
            func lockWord(_ id: String) -> XCUIElement { app.otherElements[id].descendants(matching: .any)["widget-lock-word"] }
            func texts(_ id: String) -> [String] {
                app.otherElements[id].descendants(matching: .staticText).allElementsBoundByIndex.map(\.label)
            }
            let word = lockWord("widget-lock")
            XCTAssertTrue(word.waitForExistence(timeout: 15), "the lock-screen layout is drawn (\(name))")
            shot("word-widgets-\(name)")
            let caption = app.staticTexts["widget-ref-caption"].frame.height
            // An element's frame is the size of what it draws: one character is drawn at the square's height, two to
            // four characters at half of it (each line of the four the same as the two), all much taller than the
            // reading line, which follows the text size.
            let one = lockWord("widget-lock-one").frame
            let two = word.frame
            let four = lockWord("widget-lock-four").descendants(matching: .staticText).allElementsBoundByIndex
            XCTAssertGreaterThanOrEqual(one.height, 72, "one character fills the square (\(name))")
            XCTAssertGreaterThanOrEqual(one.height, 2 * caption, "the word is much taller than the reading line (\(name))")
            XCTAssertEqual(two.height, one.height / 2, accuracy: 4, "two characters are drawn at half the height (\(name))")
            XCTAssertLessThanOrEqual(two.width, 73, "two characters fit the square's width (\(name))")
            XCTAssertEqual(four.count, 2, "four characters wrap onto two lines (\(name))")
            XCTAssertEqual(four.first?.frame.height ?? 0, two.height, accuracy: 1, "four characters are drawn at the size of two (\(name))")
            XCTAssertEqual(word.label, "天气")
            // The reading order (word first) is the word's accessibilitySortPriority; XCUI lists by position, so only
            // what is read is asserted here.
            XCTAssertEqual(texts("widget-lock").sorted(), ["tiān qì", "test weather", "天气"].sorted(),
                           "the lock layout reads the word, the reading and the meaning (\(name))")
            XCTAssertEqual(texts("widget-lock-no-reading").sorted(), ["A", "test letter"],
                           "a word with no reading reads word and meaning (\(name))")
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '今天天气很好'")).firstMatch.exists,
                          "the home layout is drawn (\(name))")
            // Nothing is clipped except what the layout cuts on purpose: a meaning too long for its room ends in an
            // ellipsis, and that is the one text-clipped issue accepted, found by its element's label. The home
            // widget's own text sits in a fixed area, so its issues (and no others) are accepted by their frame.
            // The other accepted issue is "Dynamic Type font sizes are partially unsupported" on text inside a lock
            // widget: the widget is a fixed 160 x 72 pt, the word's size is its square by design and the small text
            // truncates to the room rather than growing past it. Only text inside the lock widgets' frames is
            // accepted; the screenshots (word-widgets-default and -largest, attached to the run) are kept.
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "word-widgets-\(name)"
            attachment.lifetime = .keepAlways
            add(attachment)
            let locks = ["", "-one", "-four", "-long", "-no-reading"].map { app.otherElements["widget-lock\($0)"].frame.insetBy(dx: -1, dy: -1) }
            let home = app.otherElements["widget-home"].frame.insetBy(dx: -1, dy: -1)
            try app.performAccessibilityAudit(for: .all) { issue in
                guard let element = issue.element else { return false }
                switch issue.auditType {
                case .textClipped: return element.label == self.longMeaning || home.contains(element.frame)
                case .dynamicType: return locks.contains { $0.contains(element.frame) }
                default: return false
                }
            }
            app.terminate()
        }
    }
}
