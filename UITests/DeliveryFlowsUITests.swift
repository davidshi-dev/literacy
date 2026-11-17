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

        let online = launch(capture: nil, extra: ["-uitest-server", "recording", "-uitest-probes", "-uitest-keep"])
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
        executionTimeAllowance = 120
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

        let online = launch(capture: nil, extra: ["-uitest-server", "recording", "-uitest-probes", "-uitest-keep"])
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

    /// The usage events the stand-in server has been sent, by name (the delivery probe's `usage=` part).
    private func usage(_ app: XCUIApplication) -> [String: Int] {
        let probe = app.descendants(matching: .any).matching(identifier: "delivery").firstMatch
        let text = (probe.value as? String ?? "").components(separatedBy: " ").first { $0.hasPrefix("usage=") } ?? ""
        let pairs = text.dropFirst("usage=".count).split(separator: ",").compactMap { part -> (String, Int)? in
            let pair = part.split(separator: ":")
            return pair.count == 2 ? Int(pair[1]).map { (String(pair[0]), $0) } : nil
        }
        return Dictionary(uniqueKeysWithValues: pairs)
    }

    /// Waits at most 30 s for `name` to be recorded more than `above` times; returns its count.
    private func waitForUsage(_ name: String, in app: XCUIApplication, above: Int = 0) -> Int {
        let deadline = Date().addingTimeInterval(30)
        var found = usage(app)[name] ?? 0
        while found <= above, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.5)
            found = usage(app)[name] ?? 0
        }
        return found
    }

    /// 007 Story 7: finishing the first-run setup is one usage event (the More menu's Setup is covered by test05).
    func test07_finishingFirstRunSetupRecordsExactlyOneEvent() throws {
        executionTimeAllowance = 120
        let app = launch(capture: nil, extra: ["-uitest-fresh-setup", "-uitest-server", "recording", "-uitest-probes"])
        XCTAssertTrue(app.navigationBars["Set up Literacy"].waitForExistence(timeout: 15), "first-run setup is shown")
        // The stand-in server's folder outlives a launch, so an earlier flow's events are counted from here.
        let before = usage(app)["setupCompleted"] ?? 0
        app.buttons["Done"].tap()
        XCTAssertEqual(waitForUsage("setupCompleted", in: app, above: before), before + 1, "one setup completion")
        XCTAssertEqual(usage(app)["setupCompleted"], before + 1, "and still one")
    }

    /// 007 Story 7: accepting a rejected passage is one usage event.
    func test06_acceptingARejectedPassageRecordsExactlyOneEvent() throws {
        executionTimeAllowance = 120
        let app = launch(capture: try fixture(.outline),
                         extra: ["-uitest-pictures", "first", "-uitest-server", "recording", "-uitest-probes"])
        let outline = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Picture: '")).firstMatch
        XCTAssertTrue(outline.waitForExistence(timeout: 30), "the first passage shows as an outline")
        outline.tap()
        XCTAssertEqual(waitForUsage("rejectedPassageAccepted", in: app), 1, "one accept")
        XCTAssertEqual(usage(app)["rejectedPassageAccepted"], 1, "and still one")
    }

    /// 007 Story 7: the owner picking a language is one `languageChanged`; the automatic fallback to English is none.
    func test08_aLanguageChangeRecordsOneEventAndTheFallbackNone() throws {
        executionTimeAllowance = 180
        // Without the catalog the simulator reports every pair unsupported, so a stored French falls back to English.
        let fallback = launch(capture: nil, extra: ["-uitest-server", "recording", "-uitest-probes", "-language.native", "fr"])
        let before = usage(fallback)["languageChanged"] ?? 0
        openMore(fallback, "Languages")
        XCTAssertTrue(fallback.staticTexts.containing(NSPredicate(format: "label CONTAINS 'set back to English'"))
            .firstMatch.waitForExistence(timeout: 10), "the fallback happened")
        XCTAssertEqual(usage(fallback)["languageChanged"] ?? 0, before, "the fallback recorded no language change")
        fallback.terminate()

        let app = launch(capture: nil, extra: ["-uitest-server", "recording", "-uitest-probes", "-uitest-catalog", "on",
                                              "-language.native", "en", "-language.fellBack", "NO"])
        let start = usage(app)["languageChanged"] ?? 0
        openMore(app, "Languages")
        app.buttons["My language, English"].tap()
        let french = app.buttons["French"]
        XCTAssertTrue(french.waitForExistence(timeout: 10), "French is offered")
        french.tap()
        XCTAssertTrue(app.buttons["My language, French"].waitForExistence(timeout: 5), "choice saved")
        XCTAssertEqual(waitForUsage("languageChanged", in: app, above: start), start + 1, "one language change")
        XCTAssertEqual(usage(app)["languageChanged"], start + 1, "and still one")
    }

    /// 007 Story 7: each listed action, performed once, is one usage event of that name at the stand-in server.
    func test05_eachUsageActionRecordsExactlyOneEvent() throws {
        executionTimeAllowance = 240
        let app = launch(capture: try fixture(.chinese),
                         extra: ["-uitest-server", "recording", "-uitest-probes", "-uitest-seed", "3", "-uitest-reseed", "YES"])
        let usage = { self.usage($0) }
        let count = { self.waitForUsage($0, in: app) }
        // The stand-in server's folder outlives a launch, so reports filed by an earlier flow are counted from here.
        let reportsBefore = usage(app)["reportFiled"] ?? 0

        let passage = app.buttons["EN: 主屏幕与 App资源库"]
        XCTAssertTrue(passage.waitForExistence(timeout: 30), "the passage is translated")
        passage.tap()
        XCTAssertTrue(app.navigationBars["Words"].waitForExistence(timeout: 5), "word sheet")
        XCTAssertEqual(count("wordSheetOpened"), 1, "opening the word sheet")
        app.buttons["Speak"].firstMatch.tap()
        XCTAssertEqual(count("spoken"), 1, "speaking once")
        let first = app.staticTexts["主"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        swipeRowLeft(first)
        app.buttons["Merge ↓"].tap()
        XCTAssertEqual(count("passageMerged"), 1, "one merge")
        let merged = app.staticTexts["主屏"]
        XCTAssertTrue(merged.waitForExistence(timeout: 5))
        swipeRowLeft(merged)
        app.buttons["Split"].tap()
        XCTAssertEqual(count("passageSplit"), 1, "one split")
        app.buttons["Done"].tap()
        let report = app.buttons["Report"].firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: 10), "the report button is on the screen")
        report.tap()
        let description = app.textFields["Describe it"].firstMatch
        XCTAssertTrue(description.waitForExistence(timeout: 10), "the form opened")
        description.tap()
        description.typeText("usage flow")
        app.buttons["Save"].tap()
        XCTAssertEqual(waitForUsage("reportFiled", in: app, above: reportsBefore) - reportsBefore, 1, "one report filed")
        app.buttons["Close"].tap()

        _ = listCount(app)
        openMore(app, "Debug mode")
        XCTAssertEqual(count("debugModeToggled"), 1, "debug mode toggled once")
        openMore(app, "Setup")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertEqual(count("setupCompleted"), 1, "setup finished once")
        app.buttons["3"].tap()
        XCTAssertEqual(count("listFiltered"), 1, "one filter")
        app.buttons["All"].tap()
        try XCTUnwrap(row(app, "通用")).buttons["Unfamiliar"].firstMatch.tap()
        app.buttons["3 · Know"].tap()
        XCTAssertEqual(count("triageTaken"), 1, "one triage action")
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("screen")
        XCTAssertEqual(count("listSearched"), 1, "one search")
        try openDetail(app, of: "幕")
        XCTAssertEqual(count("entryOpened"), 1, "one entry opened")
        app.swipeUp()
        app.buttons["Delete word"].tap()
        app.buttons["Delete"].tap()
        XCTAssertEqual(count("entryDeleted"), 1, "one entry deleted")
        let final = usage(app)
        for name in ["wordSheetOpened", "spoken", "passageMerged", "passageSplit", "listFiltered", "listSearched",
                     "entryOpened", "entryDeleted", "triageTaken", "debugModeToggled", "setupCompleted", "reportFiled"] {
            XCTAssertEqual((final[name] ?? 0) - (name == "reportFiled" ? reportsBefore : 0), 1,
                           "\(name) was recorded exactly once: \(final)")
        }
    }
}
