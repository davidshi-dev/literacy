import XCTest

/// Telemetry delivery (007-telemetry-logging Story 4) against the stand-in server (`-uitest-server`): the Worker
/// isn't reachable from the simulator and it can't drop its network, so a transport behind the same protocol records
/// each request or holds it.
@MainActor
final class DeliveryFlowsUITests: CaptureFlowTestCase {
    private struct Numbers {
        var recorded = -1, unsent = -1, duplicates = -1, han = -1
    }

    private func numbers(_ app: XCUIApplication) -> Numbers {
        let probe = app.descendants(matching: .any).matching(identifier: "delivery").firstMatch
        guard probe.waitForExistence(timeout: 10) else { return Numbers() }
        let parsed = Self.parse(probe.value as? String ?? "")
        return Numbers(recorded: parsed["recorded"] ?? -1, unsent: parsed["unsent"] ?? -1,
                       duplicates: parsed["duplicates"] ?? -1, han: parsed["han"] ?? -1)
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
                       "numbers only", "Never its text", "short technical message", "Screenshots, the text read",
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
}
