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

    /// Story 1: both widget layouts, drawn by the gallery at default and the largest text size, pass the audit;
    /// the lock-screen layout takes at most two lines (a headline and a caption) even at the largest size.
    func test04_theWidgetsDrawAtDefaultAndLargestTextAndPassTheAudit() throws {
        executionTimeAllowance = 120
        for (name, extra) in [("default", [String]()), ("largest", largest)] {
            let app = launch(capture: nil, extra: ["-uitest-word-widget", "YES"] + extra)
            let lock = app.descendants(matching: .any)["widget-lock"]
            let home = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '今天天气很好'")).firstMatch
            XCTAssertTrue(lock.waitForExistence(timeout: 15), "the lock-screen layout is drawn (\(name))")
            XCTAssertTrue(home.exists, "the home layout is drawn (\(name))")
            XCTAssertTrue(lock.label.contains("天气") && lock.label.contains("tiān qì") && lock.label.contains("test weather"),
                          "the lock layout reads word, reading and meaning (\(name)): \(lock.label)")
            let headline = app.staticTexts["widget-ref-headline"].frame.height
            let caption = app.staticTexts["widget-ref-caption"].frame.height
            XCTAssertLessThanOrEqual(lock.frame.height, name == "largest" ? headline + caption + 8 : 72,
                                     "the lock layout is two lines at the largest size and fits 72 pt at the default (\(name))")
            shot("word-widgets-\(name)")
            // A widget's text lives in a fixed area (160 x 72 pt) and its line limits are the design, so the audit
            // flags text inside the two widget views as "may be clipped" (the screenshot above is kept). Only those
            // issues are accepted; what the limits must hold is asserted above. An issue with no element is not.
            let widgets = [lock.frame, home.frame].map { $0.insetBy(dx: -1, dy: -1) }
            try app.performAccessibilityAudit(for: .all) { issue in
                guard issue.auditType == .textClipped, let frame = issue.element?.frame,
                      widgets.contains(where: { $0.contains(frame) }) else { return false }
                return true
            }
            app.terminate()
        }
    }
}
