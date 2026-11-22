import XCTest

/// The progress report (020-progress-report) on `-uitest-seed-progress`: a year of weekly sightings and this week's two
/// answers, so this week reads 1 new word, 1 moved up, 50% right, 2 cards answered, 3 words met, coverage 33%.
@MainActor
final class ProgressFlowsUITests: PracticeFlowTestCase {

    /// Stories 1 and 2: the summary line is on Practice, opens the screen, and the numbers are the seed's.
    func test01_theSummaryLineOpensTheProgressScreenWithTheSeededNumbers() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed-progress", "YES"])
        openPractice(app)
        let line = app.buttons["practice-summary"]
        XCTAssertTrue(line.waitForExistence(timeout: 10), "the summary line is on Practice")
        XCTAssertTrue(line.label.contains("1 new word, 1 moved up, 50% right"), "the line reads this week: \(line.label)")
        line.tap()
        let week = app.descendants(matching: .any)["progress-this-week"]
        XCTAssertTrue(week.waitForExistence(timeout: 5), "the progress screen opens")
        for part in ["Words met, 3", "New words, 1", "Words practised, 2", "Cards answered, 2", "Right, 50%"] {
            XCTAssertTrue(app.staticTexts[part].exists, "this week shows \(part): \(week.debugDescription)")
        }
        XCTAssertTrue(app.descendants(matching: .any)["progress-chart"].exists, "the chart is shown")
        XCTAssertTrue(app.staticTexts["升级, moved up from Recognize to Know"].exists, "the word that moved up is listed")
        XCTAssertTrue(app.staticTexts["This week, 33%"].exists, "this week's coverage is shown")
    }

    /// Looks: the progress screen at the largest text size.
    func test02_accessibilityAtTheLargestTextSize() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-seed-progress", "YES", "-UIPreferredContentSizeCategoryName",
                                               "UICTContentSizeCategoryAccessibilityXXXL"])
        openPractice(app)
        let line = app.buttons["practice-summary"]
        XCTAssertTrue(line.waitForExistence(timeout: 10), "the summary line is on Practice")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])   // the summary line
        line.tap()
        XCTAssertTrue(app.descendants(matching: .any)["progress-this-week"].waitForExistence(timeout: 5))
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
    }

    /// Edge case: with no answers the line says so and still opens the screen.
    func test03_noPracticeStillOpens() throws {
        executionTimeAllowance = 90
        let app = launch(capture: nil, extra: ["-uitest-seed", "3"])
        openPractice(app)
        let line = app.buttons["practice-summary"]
        XCTAssertTrue(line.waitForExistence(timeout: 10), "the summary line is on Practice")
        XCTAssertTrue(line.label.contains("No practice this week"), "the line says so: \(line.label)")
        line.tap()
        XCTAssertTrue(app.descendants(matching: .any)["progress-this-week"].waitForExistence(timeout: 5), "the screen opens")
    }
}
