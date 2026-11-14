import XCTest

/// Telemetry delivery (007-telemetry-logging Story 4) against the stand-in server (`-uitest-server`): the Worker
/// isn't reachable from the simulator and it can't drop its network, so a transport behind the same protocol records
/// each request or holds it.
@MainActor
final class DeliveryFlowsUITests: CaptureFlowTestCase {
    private struct Numbers {
        var recorded = -1, unsent = -1, duplicates = -1, han = -1, reports = -1, feedbackImages = -1
        var reportParts = ""
    }

    private func numbers(_ app: XCUIApplication) -> Numbers {
        let probe = app.descendants(matching: .any).matching(identifier: "delivery").firstMatch
        guard probe.waitForExistence(timeout: 10) else { return Numbers() }
        let parsed = Self.parse(probe.value as? String ?? "")
        var result = Numbers(recorded: parsed["recorded"] ?? -1, unsent: parsed["unsent"] ?? -1,
                             duplicates: parsed["duplicates"] ?? -1, han: parsed["han"] ?? -1,
                             reports: parsed["reports"] ?? -1, feedbackImages: parsed["feedbackImages"] ?? -1)
        let text = probe.value as? String ?? ""
        result.reportParts = text.components(separatedBy: " ").first { $0.hasPrefix("reportParts=") }
            .map { String($0.dropFirst("reportParts=".count)) } ?? ""
        return result
    }

    /// Waits at most `timeout` seconds for the probe to satisfy `done`; returns the last numbers read.
    private func wait(_ app: XCUIApplication, timeout: TimeInterval, until done: (Numbers) -> Bool) -> Numbers {
        let deadline = Date().addingTimeInterval(timeout)
        var latest = numbers(app)
        while !done(latest), Date() < deadline {
            Thread.sleep(forTimeInterval: 0.5)
            latest = numbers(app)
        }
        return latest
    }

    /// Five captures taken offline stay on the phone through a force-quit, then arrive once each, with the install id
    /// and no captured text, within a minute of the next launch with a connection.
    func test01_telemetryRecordedOfflineArrivesOnceAfterARelaunch() throws {
        let texts = ["蓝牙键盘连接", "存储空间不足", "同步日历事件", "系统偏好设定", "输入法切换键"]
        let paths = try texts.enumerated().map { try fixture(CaptureFixture.custom("delivery\($0.offset)", [$0.element])) }

        let offline = launch(capture: paths.joined(separator: ":"),
                             extra: ["-uitest-server", "offline", "-uitest-probes"])
        let before = wait(offline, timeout: 10) { $0.recorded >= 0 }
        for text in texts {
            XCTAssertTrue(offline.buttons["EN: \(text)"].waitForExistence(timeout: 30), "\(text) was translated")
            XCTAssertTrue(summary(offline).waitForExistence(timeout: 15), "\(text) was collected")
            offline.buttons["Close"].tap()
        }
        let held = wait(offline, timeout: 15) { $0.unsent >= 5 }
        XCTAssertGreaterThanOrEqual(held.unsent, 5, "the five captures wait on the phone")
        XCTAssertEqual(held.recorded, before.recorded, "offline, nothing reached the server")
        offline.terminate()

        let online = launch(capture: nil, extra: ["-uitest-server", "recording", "-uitest-probes"])
        let sent = wait(online, timeout: 60) { $0.unsent == 0 && $0.recorded >= before.recorded + 5 }
        XCTAssertEqual(sent.unsent, 0, "everything waiting was sent within a minute")
        XCTAssertGreaterThanOrEqual(sent.recorded, before.recorded + 5, "the five events arrived")
        XCTAssertEqual(sent.duplicates, 0, "each entry arrived once")
        XCTAssertEqual(sent.han, 0, "no captured text was sent")
    }

    /// More has "What is sent", one tap away, and it names every kind of thing telemetry and a report send, in plain
    /// words, at the largest text size, with every control labelled. (The unit test keeps its list in step with the
    /// fields the app sends.)
    func test02_theWhatIsSentScreenIsOneTapFromMoreAndReadable() throws {
        let app = launch(capture: nil,
                         extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        openMore(app, "What is sent")
        XCTAssertTrue(app.navigationBars["What is sent"].waitForExistence(timeout: 5), "the screen opened")
        for phrase in ["always on", "random id for this install", "language pair", "How each step",
                       "numbers only", "Never its text", "kind and code of the error", "Screenshots, the text read",
                       "report you file"] {
            let match = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", phrase)).firstMatch
            var found = match.exists
            for _ in 0..<12 where !found {
                app.swipeUp()
                found = match.exists
            }
            XCTAssertTrue(found, "the screen says \(phrase)")
        }
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion])
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["More"].waitForExistence(timeout: 5), "and Done goes back")
    }

    /// A report filed offline, from a drawn capture, stays on the phone with its images through a force-quit, then
    /// goes out once with its JSON and both images, is shown as sent, and no image remains on the phone.
    func test03_aReportFiledOfflineIsSentOnceAndItsImagesAreDeleted() throws {
        let screen = try fixture(CaptureFixture.custom("reportdelivery", ["蓝牙键盘连接说明"]))
        let offline = launch(capture: screen, extra: ["-uitest-server", "offline", "-uitest-probes"])
        XCTAssertTrue(offline.buttons["EN: 蓝牙键盘连接说明"].waitForExistence(timeout: 30), "translated")
        let before = wait(offline, timeout: 10) { $0.recorded >= 0 }

        offline.buttons["Report"].firstMatch.tap()
        let description = offline.textFields["Describe it"].firstMatch
        XCTAssertTrue(description.waitForExistence(timeout: 10), "the form opened")
        description.tap()
        description.typeText("Delivery flow report")
        offline.buttons["Save"].tap()
        let held = wait(offline, timeout: 15) { $0.feedbackImages >= 2 }
        XCTAssertGreaterThanOrEqual(held.feedbackImages, 2, "both images are on the phone while it waits")
        XCTAssertEqual(held.reports, before.reports, "offline, no report reached the server")
        offline.terminate()

        let online = launch(capture: nil, extra: ["-uitest-server", "recording", "-uitest-probes"])
        let sent = wait(online, timeout: 60) { $0.reports >= before.reports + 1 && $0.feedbackImages == 0 }
        XCTAssertEqual(sent.reports, before.reports + 1, "the report arrived exactly once")
        XCTAssertEqual(sent.reportParts, "original,report,translated", "with its JSON and both images")
        XCTAssertEqual(sent.feedbackImages, 0, "no report image is left on the phone")

        openMore(online, "Reports")
        XCTAssertTrue(online.staticTexts["Sent"].waitForExistence(timeout: 10), "the list shows it as sent")
    }

    /// The report form counts a long description once it nears 2,000 characters (the server's limit) and stops there.
    func test04_theReportFormShowsACounterNearTheLimitAndStopsTypingAtIt() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-server", "offline"])
        let report = app.buttons["Report"].firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: 30), "the Report button is on the first screen")
        report.tap()
        let description = app.textFields["Describe it"].firstMatch
        XCTAssertTrue(description.waitForExistence(timeout: 10), "the form opened")
        description.tap()
        // Once it holds text the field is no longer found by its placeholder: the description is the form's first field.
        let field = app.textFields.firstMatch
        let counter = app.staticTexts["descriptionCounter"]

        field.typeText(String(repeating: "a", count: 1_700))
        XCTAssertFalse(counter.exists, "no counter far from the limit")
        field.typeText(String(repeating: "b", count: 150))
        XCTAssertTrue(counter.waitForExistence(timeout: 5), "the counter shows near the limit")
        XCTAssertEqual(counter.label, "1,850 of 2,000 characters", "and VoiceOver reads it")

        field.typeText(String(repeating: "c", count: 250))   // 100 more than fits
        let atLimit = NSPredicate(format: "label BEGINSWITH '2,000 of 2,000'")
        expectation(for: atLimit, evaluatedWith: counter)
        waitForExpectations(timeout: 10)
        XCTAssertEqual((field.value as? String)?.count, 2_000, "typing stopped at the limit")
        XCTAssertTrue(app.staticTexts["descriptionCutNote"].waitForExistence(timeout: 5), "and a cue says the text was cut")
    }
}
